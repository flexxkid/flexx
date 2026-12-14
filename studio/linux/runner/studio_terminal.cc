#include "studio_terminal.h"

#include <errno.h>
#include <fcntl.h>
#include <glib-unix.h>
#include <pty.h>
#include <signal.h>
#include <sys/wait.h>
#include <unistd.h>

#include <array>
#include <map>

namespace {

constexpr size_t kInputLimit = 1024 * 1024;

struct TerminalBridge;

struct Terminal {
  TerminalBridge* bridge;
  int64_t id;
  GPid pid;
  int fd;
  guint reader = 0;
  guint writer = 0;
  guint watcher = 0;
  bool listening = false;
  bool exited = false;
  int exit_code = 0;
  GByteArray* input = g_byte_array_new();

  void CloseMaster() {
    if (reader) g_source_remove(reader);
    if (writer) g_source_remove(writer);
    reader = writer = 0;
    if (fd >= 0) close(fd);
    fd = -1;
  }

  ~Terminal() {
    CloseMaster();
    g_byte_array_unref(input);
  }
};

struct TerminalBridge {
  FlMethodChannel* channel;
  std::map<int64_t, Terminal*> sessions;
  int64_t next_id = 0;

  ~TerminalBridge() {
    fl_method_channel_set_method_call_handler(channel, nullptr, nullptr, nullptr);
    for (const auto& entry : sessions) {
      Terminal* terminal = entry.second;
      if (terminal->watcher) g_source_remove(terminal->watcher);
      if (!terminal->exited) {
        kill(-terminal->pid, SIGHUP);
        kill(terminal->pid, SIGKILL);
        // Leave reaping to GLib even if the window is destroyed before exit.
        g_child_watch_add(terminal->pid, [](GPid child, gint, gpointer) {
          g_spawn_close_pid(child);
        }, nullptr);
      }
      delete terminal;
    }
    g_object_unref(channel);
  }
};

void Emit(Terminal* terminal, const char* event, FlValue* value) {
  g_autoptr(FlValue) body = fl_value_new_map();
  fl_value_set_string_take(body, "id", fl_value_new_int(terminal->id));
  fl_value_set_string_take(body, event, value);
  fl_method_channel_invoke_method(terminal->bridge->channel, "terminalEvent",
                                  body, nullptr, nullptr, nullptr);
}

enum class ReadResult { more, drained, closed };

ReadResult Drain(Terminal* terminal) {
  if (terminal->fd < 0) return ReadResult::closed;
  std::array<uint8_t, 16384> buffer;
  size_t used = 0;
  ReadResult result = ReadResult::more;
  while (used < buffer.size()) {
    const ssize_t count = read(terminal->fd, buffer.data() + used,
                               buffer.size() - used);
    if (count > 0) {
      used += static_cast<size_t>(count);
    } else if (count == 0 || errno != EINTR) {
      result = count < 0 && (errno == EAGAIN || errno == EWOULDBLOCK)
                   ? ReadResult::drained : ReadResult::closed;
      break;
    }
  }
  if (used) Emit(terminal, "bytes", fl_value_new_uint8_list(buffer.data(), used));
  return result;
}

gboolean Pump(Terminal* terminal) {
  const auto result = Drain(terminal);
  if (result == ReadResult::more) return G_SOURCE_CONTINUE;
  if (terminal->exited) {
    Emit(terminal, "exitCode", fl_value_new_int(terminal->exit_code));
    terminal->bridge->sessions.erase(terminal->id);
    delete terminal;
    return G_SOURCE_REMOVE;
  }
  if (result == ReadResult::closed) {
    terminal->CloseMaster();
    return G_SOURCE_REMOVE;
  }
  return G_SOURCE_CONTINUE;
}

gboolean ReadReady(gint fd, GIOCondition condition, gpointer data) {
  return Pump(static_cast<Terminal*>(data));
}

gboolean WriteReady(gint fd, GIOCondition condition, gpointer data) {
  auto* terminal = static_cast<Terminal*>(data);
  auto* input = terminal->input;
  while (input->len > 0) {
    const ssize_t written = write(fd, input->data, input->len);
    if (written > 0) {
      g_byte_array_remove_range(input, 0, static_cast<guint>(written));
    } else if (written < 0 && (errno == EAGAIN || errno == EWOULDBLOCK)) {
      return G_SOURCE_CONTINUE;
    } else if (written == 0 || errno != EINTR) {
      g_byte_array_set_size(input, 0);
    }
  }
  terminal->writer = 0;
  return G_SOURCE_REMOVE;
}

void ChildExited(GPid pid, gint status, gpointer data) {
  auto* terminal = static_cast<Terminal*>(data);
  terminal->watcher = 0;
  terminal->exited = true;
  terminal->exit_code = WIFEXITED(status) ? WEXITSTATUS(status) : -WTERMSIG(status);
  g_spawn_close_pid(pid);
  // If output exceeds one dispatch, keep the read watch until the remaining
  // bytes are drained, then emit exit. A retained slave cannot hold exit open.
  if (terminal->listening) Pump(terminal);
}

const char* StringArg(FlValue* args, const char* key) {
  FlValue* value = fl_value_lookup_string(args, key);
  return value && fl_value_get_type(value) == FL_VALUE_TYPE_STRING
             ? fl_value_get_string(value)
             : nullptr;
}

int64_t IntArg(FlValue* args, const char* key) {
  FlValue* value = fl_value_lookup_string(args, key);
  return value && fl_value_get_type(value) == FL_VALUE_TYPE_INT
             ? fl_value_get_int(value)
             : 0;
}

void Start(TerminalBridge* bridge, FlMethodCall* call, FlValue* args) {
  const char* executable = StringArg(args, "executable");
  const char* argument = StringArg(args, "argument");
  const char* directory = StringArg(args, "directory");
  g_autofree gchar* executable_path =
      executable ? g_find_program_in_path(executable) : nullptr;
  if (!executable_path || !argument || !directory) {
    fl_method_call_respond_error(call, "terminal-start",
                                 "Terminal executable or directory is unavailable.",
                                 nullptr, nullptr);
    return;
  }

  gchar* argv[] = {executable_path, const_cast<char*>(argument), nullptr};
  gchar** environment = g_get_environ();
  environment = g_environ_setenv(environment, "TERM", "xterm-256color", TRUE);

  int master = -1;
  struct winsize size = {};
  size.ws_row = 24;
  size.ws_col = 80;
  const pid_t pid = forkpty(&master, nullptr, nullptr, &size);
  if (pid == 0) {
    if (chdir(directory) != 0) {
      constexpr char message[] = "Could not enter the terminal directory.\r\n";
      const ssize_t ignored = write(STDERR_FILENO, message, sizeof(message) - 1);
      (void)ignored;
      _exit(126);
    }
    execve(executable_path, argv, environment);
    constexpr char message[] = "Could not start the terminal program.\r\n";
    const ssize_t ignored = write(STDERR_FILENO, message, sizeof(message) - 1);
    (void)ignored;
    _exit(127);
  }
  g_strfreev(environment);

  if (pid < 0) {
    fl_method_call_respond_error(call, "terminal-start", "forkpty failed.",
                                 nullptr, nullptr);
    return;
  }

  if (fcntl(master, F_SETFD, FD_CLOEXEC) < 0 ||
      fcntl(master, F_SETFL, O_NONBLOCK) < 0) {
    close(master);
    kill(pid, SIGKILL);
    g_child_watch_add(pid, [](GPid child, gint status, gpointer data) {
      g_spawn_close_pid(child);
    }, nullptr);
    fl_method_call_respond_error(call, "terminal-start",
                                 "Could not configure the PTY.", nullptr, nullptr);
    return;
  }

  const int64_t id = ++bridge->next_id;
  auto* terminal = new Terminal{bridge, id, pid, master};
  bridge->sessions.emplace(id, terminal);
  terminal->watcher = g_child_watch_add(pid, ChildExited, terminal);
  g_autoptr(FlValue) result = fl_value_new_map();
  fl_value_set_string_take(result, "id", fl_value_new_int(id));
  fl_value_set_string_take(result, "pid", fl_value_new_int(pid));
  fl_method_call_respond_success(call, result, nullptr);
}

void Handle(FlMethodChannel* channel, FlMethodCall* call, gpointer data) {
  auto* bridge = static_cast<TerminalBridge*>(data);
  const char* method = fl_method_call_get_name(call);
  FlValue* args = fl_method_call_get_args(call);
  if (g_str_equal(method, "start")) {
    Start(bridge, call, args);
    return;
  }

  const auto entry = bridge->sessions.find(IntArg(args, "id"));
  if (entry == bridge->sessions.end()) {
    fl_method_call_respond_success(call, nullptr, nullptr);
    return;
  }

  Terminal* terminal = entry->second;
  if (g_str_equal(method, "listen") && !terminal->listening) {
    terminal->listening = true;
    terminal->reader = g_unix_fd_add_full(
        G_PRIORITY_DEFAULT_IDLE, terminal->fd,
        static_cast<GIOCondition>(G_IO_IN | G_IO_HUP | G_IO_ERR),
        ReadReady, terminal, nullptr);
    if (terminal->exited) Pump(terminal);
  } else if (g_str_equal(method, "signal") && !terminal->exited) {
    const int64_t signal = IntArg(args, "signal");
    if (signal == SIGHUP || signal == SIGKILL) {
      kill(terminal->pid, signal);
    }
  } else if (g_str_equal(method, "resize") && terminal->fd >= 0) {
    const int64_t rows = IntArg(args, "rows");
    const int64_t cols = IntArg(args, "cols");
    if (rows > 0 && rows <= 65535 && cols > 0 && cols <= 65535) {
      struct winsize size = {};
      size.ws_row = static_cast<unsigned short>(rows);
      size.ws_col = static_cast<unsigned short>(cols);
      ioctl(terminal->fd, TIOCSWINSZ, &size);
    }
  } else if (g_str_equal(method, "write") && terminal->fd >= 0) {
    FlValue* bytes = fl_value_lookup_string(args, "bytes");
    if (bytes && fl_value_get_type(bytes) == FL_VALUE_TYPE_UINT8_LIST) {
      const size_t size = fl_value_get_length(bytes);
      if (size > kInputLimit - terminal->input->len) {
        fl_method_call_respond_error(call, "terminal-input",
                                     "Terminal input buffer is full.", nullptr,
                                     nullptr);
        return;
      }
      g_byte_array_append(terminal->input, fl_value_get_uint8_list(bytes), size);
      if (!terminal->writer) {
        terminal->writer = g_unix_fd_add(
            terminal->fd, static_cast<GIOCondition>(G_IO_OUT | G_IO_HUP | G_IO_ERR),
            WriteReady, terminal);
      }
    }
  }
  fl_method_call_respond_success(call, nullptr, nullptr);
}

}  // namespace

void register_studio_terminal(FlView* view, GtkWidget* window) {
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  auto* bridge = new TerminalBridge{fl_method_channel_new(
      fl_engine_get_binary_messenger(fl_view_get_engine(view)),
      "flexx/terminal", FL_METHOD_CODEC(codec)), {}};
  fl_method_channel_set_method_call_handler(bridge->channel, Handle, bridge,
                                            nullptr);
  g_object_set_data_full(G_OBJECT(window), "flexx-terminal-bridge", bridge,
                         [](gpointer data) { delete static_cast<TerminalBridge*>(data); });
}
