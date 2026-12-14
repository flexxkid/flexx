# Flexx

**A programming language, a compiler and a place to bring your ideas to life.**

Flexx began with a simple question: what does it take to build a programming language from scratch and turn it into something people can actually use?

The result is a complete programming environment made up of three connected projects:

- **Flexx Language** — a programming language designed to be readable and enjoyable to use.
- **Flexx Compiler** — the engine that translates Flexx programs into executable bytecode.
- **Flexx Studio** — a desktop IDE for writing, running, inspecting and debugging Flexx programs.

You can use Flexx to learn programming, solve everyday problems, experiment with algorithms or explore what happens behind the scenes when a program runs.

And if you enjoy building things simply to understand how they work, you are in the right place.

---

## Table of contents

- [Getting started](#getting-started)
- [The Flexx language](#the-flexx-language)
- [The Flexx compiler](#the-flexx-compiler)
- [Flexx Studio](#flexx-studio)
- [How everything works together](#how-everything-works-together)
- [Building and testing](#building-and-testing)
- [Project structure](#project-structure)
- [Contributing](#contributing)
- [Project status](#project-status)

---

## Getting started

Flexx source files use the `.flexx` extension. Compiled bytecode files use `.fxb`.

The compiler is written in Dart, while Flexx Studio is built with Flutter.

The desktop application has been built and tested on Linux x86-64.

### Install the compiler

With the Dart SDK installed, clone the repository and run:

```bash
git clone https://github.com/flexxkid/flexx.git
cd flexx

dart pub get

bash scripts/install_compiler.sh
```

Make sure your local executable directory is available through your PATH.

```bash
export PATH="$HOME/.local/bin:$PATH"
```

Confirm the installation:

```bash
flexx --version
```

### Write your first program

Create a file named `hello.flexx`.

```text
Flexx {
    print "Hello, Flexx!";
}
```

Run it:

```bash
flexx run hello.flexx
```

Output:

```text
Hello, Flexx!
```

Congratulations. You have just written and executed your first Flexx program.

---

## The Flexx language

Flexx is a dynamically typed programming language with a familiar, block-based syntax.

A complete program starts with `Flexx` followed by a block containing its instructions.

The language supports:

| Feature | Purpose |
|---|---|
| Variables and constants | Store values and protect fixed bindings |
| Arithmetic | Perform mathematical calculations |
| Conditions | Make decisions |
| Loops | Repeat operations |
| Functions | Organize reusable logic |
| Recursion | Solve problems through repeated function calls |
| Closures | Retain state between function calls |
| Lists | Store ordered collections |
| Dictionaries | Store associated keys and values |
| Modules | Organize programs across multiple files |
| Standard library | Work with numbers, strings and collections |

### Variables and constants

Use `let` for values that can change and `const` for bindings that should remain fixed.

```text
Flexx {
    let player = "Nova";
    let score = 100;

    const bonus = 50;

    score += bonus;

    print player;
    print score;
}
```

### Example 1 — The arcade score calculator

**Difficulty: Beginner**

Imagine you have just finished an arcade game. You collected some coins, defeated a few enemies and earned a bonus.

Instead of calculating your score manually, let Flexx do the work.

```text
Flexx {
    let coins = 12;
    let enemies = 5;

    const coinPoints = 10;
    const enemyPoints = 25;

    let score = coins * coinPoints
        + enemies * enemyPoints;

    if (score >= 200) {
        score += 50;
        print "Bonus unlocked!";
    }

    print "Final score: " + score;
}
```

Output:

```text
Bonus unlocked!
Final score: 295.0
```

This example introduces variables, constants, arithmetic, conditional statements and text output.

Try changing the number of coins or enemies to see how your score changes.

Run the example:

```bash
flexx run examples/readme/arcade.flexx
```

### Example 2 — The adventure inventory

**Difficulty: Intermediate**

Every good adventure needs an inventory. Our explorer is preparing for a journey and needs to know what is inside their backpack.

We can use a list to store equipment and a dictionary to keep track of supplies.

```text
Flexx {
    let equipment = [
        "Compass",
        "Torch",
        "Map"
    ];

    let supplies = {
        "food": 5,
        "water": 3
    };

    fn showInventory(items) {
        for (let i = 0; i < length(items); i++) {
            print items[i];
        }
    }

    print "Adventure inventory";

    showInventory(equipment);

    supplies["food"] = supplies["food"] - 1;

    print "Food remaining: " + supplies["food"];
    print "Water remaining: " + supplies["water"];

    if (supplies["food"] > 0) {
        print "Ready for the next adventure!";
    }
}
```

Output:

```text
Adventure inventory
Compass
Torch
Map
Food remaining: 4.0
Water remaining: 3.0
Ready for the next adventure!
```

This program demonstrates functions, loops, lists, dictionaries and collection mutation.

The same concepts can be used for shopping lists, stock records, classroom exercises and small data-processing programs.

Run the example:

```bash
flexx run examples/readme/adventure.flexx
```

### Example 3 — The tournament scoreboard

**Difficulty: Advanced**

Now imagine organizing a small gaming tournament.

Rather than putting all the logic in one file, we can create a scoring module and import it into the main program.

Project layout:

```text
tournament/
├── scoring.flexx
└── main.flexx
```

#### scoring.flexx

```text
Flexx {
    export const winPoints = 3;

    export let matches = 0;

    export fn calculate(wins, draws) {
        matches++;

        return wins * winPoints + draws;
    }
}
```

#### main.flexx

```text
Flexx {
    import "scoring.flexx" as scoring;

    let teams = ["Phoenix", "Orbit", "Comet"];
    let wins = [4, 3, 2];
    let draws = [1, 2, 3];

    let highestScore = 0;
    let champion = "";

    for (let i = 0; i < length(teams); i++) {
        let points = scoring.calculate(
            wins[i],
            draws[i]
        );

        print teams[i] + ": " + points;

        if (points > highestScore) {
            highestScore = points;
            champion = teams[i];
        }
    }

    print "Champion: " + champion;
    print "Teams processed: " + scoring.matches;
}
```

Output:

```text
Phoenix: 13.0
Orbit: 11.0
Comet: 9.0
Champion: Phoenix
Teams processed: 3.0
```

This example brings together modules, exported declarations, shared state, functions, collections and decision-making.

The imported module exposes its public declarations while retaining control over its internal state. Changes made inside the module are reflected when its exported variables are read.

Run the tournament:

```bash
flexx run examples/readme/tournament/main.flexx
```

You now have a small modular application rather than just a single-file script.

---

## The Flexx compiler

Writing a program is only the beginning. Before the computer can execute it, Flexx needs to understand what the source code means.

The compiler handles this process.

It reads the source code, checks its structure, analyzes declarations and generates bytecode instructions that the Flexx virtual machine can execute.

The compiler includes:

- A lexer that converts source code into tokens.
- A parser that constructs the abstract syntax tree.
- A semantic analyzer that checks supported language rules.
- A bytecode compiler that generates executable instructions.
- A virtual machine that executes those instructions.
- A bytecode validator that checks compiled artifacts.
- An optimizer that reduces unnecessary instructions and constants.
- A source-level debugger for examining program execution.

Flexx bytecode is executed by the Flexx virtual machine. It is not a native machine-code executable.

### Example 1 — Run a program

**Difficulty: Beginner**

Run the arcade score calculator directly from its source file.

```bash
flexx run examples/readme/arcade.flexx
```

You can also check the program without executing it.

```bash
flexx check examples/readme/arcade.flexx
```

This is useful when you want to find mistakes before running a program.

### Example 2 — Build a reusable artifact

**Difficulty: Intermediate**

Compile the adventure inventory program into a bytecode file.

```bash
flexx build examples/readme/adventure.flexx -o adventure.fxb
```

Execute the compiled artifact:

```bash
flexx run adventure.fxb
```

Inspect its instructions:

```bash
flexx inspect adventure.fxb
```

The inspector lets you see the instructions and constants generated by the compiler.

It is particularly useful if you are studying compiler construction or simply curious about how a source program becomes executable instructions.

### Example 3 — Optimize a modular program

**Difficulty: Advanced**

Suppose the tournament application grows and contains increasingly complex calculations.

You can examine its optimization report:

```bash
flexx optimize examples/readme/tournament/main.flexx --report
```

Create an optimized artifact:

```bash
flexx optimize examples/readme/tournament/main.flexx \
    -o tournament.optimized.fxb
```

Run the optimized program:

```bash
flexx run tournament.optimized.fxb
```

The optimizer can simplify supported constant expressions and reduce unnecessary bytecode while preserving program behaviour.

Actual performance improvements depend on the program being optimized.

### The interactive console

Not every experiment needs a source file.

Start the Flexx REPL:

```bash
flexx repl
```

Try entering:

```text
let score = 100;
score += 50;
print score;
```

The console remembers declarations between submissions, making it convenient for quick calculations, learning and experimenting with language features.

Use `:help` to view the interactive commands and `:exit` to leave the console.

### Command reference

| Command | Description |
|---|---|
| `flexx run` | Execute a source or bytecode file |
| `flexx check` | Validate a program |
| `flexx build` | Compile source into bytecode |
| `flexx inspect` | Display bytecode instructions |
| `flexx optimize` | Optimize a program or artifact |
| `flexx debug` | Start a debugger protocol session |
| `flexx repl` | Open the interactive console |
| `flexx --version` | Display the installed version |
| `flexx --help` | Display available commands |

---

## Flexx Studio

Flexx Studio is the dedicated desktop IDE for the Flexx programming language.

It brings editing, compilation, execution and debugging into one application so that you do not have to switch between several tools just to develop a small program.

### Install Flexx Studio

Ensure that Flutter and its Linux desktop development dependencies are installed.

Install the compiler first, then build and install Studio:

```bash
bash scripts/install_compiler.sh
bash scripts/install_studio.sh
```

Launch Flexx Studio from your desktop applications menu or run:

```bash
flexx-studio
```

### IDE features

| Feature | What you can do |
|---|---|
| Source editor | Write and edit Flexx programs |
| Syntax highlighting | Easily distinguish keywords, strings and other language elements |
| Autocomplete | Get suggestions while writing code |
| File explorer | Navigate project folders and files |
| Native file dialogs | Open and save files using system dialogs |
| Editor tabs | Work on several files at once |
| Search and replace | Find and update text |
| Compiler integration | Check, run and build programs, and run compiled artifacts |
| Problems panel | Jump to errors in the program or its imports and preview supported Quick Fixes |
| Output panel | Read compiler messages and send input to running programs |
| Integrated terminal | Run development commands |
| REPL | Experiment with the language interactively |
| Bytecode inspector | Examine instructions, constants, functions and available source locations |
| Optimizer | Analyze and build optimized artifacts |
| Visual debugger | Pause and inspect program execution |
| Breakpoints | Stop execution at selected source lines |
| Variable inspection | Examine values while a program is paused |
| Call stack | Follow active function calls |
| Theme switching | Choose a light or dark interface |
| Workspace restoration | Return to saved development sessions |
| File conflict detection | Reduce accidental overwrites of externally modified files |

### Example 1 — Your first Studio project

**Difficulty: Beginner**

Open Flexx Studio and create or open a folder for your programs.

Create `arcade.flexx`, enter the arcade example and save the file.

Select **Run** or press **F5**. Studio saves modified tabs before launching the program and shows the result in **Output**. If the program calls `input()`, enter your response there. Use **Stop** or **Shift+F5** to interrupt it.

Change the number of coins and run it again.

This is an easy way to learn how changing a program affects its result.

### Example 2 — Build a small application

**Difficulty: Intermediate**

Open the adventure inventory example in Studio.

Use autocomplete while editing the program, check it for errors and run it to see the inventory.

When you are satisfied with the result, use Build to generate a compiled bytecode artifact.

Open the generated `.fxb` file in Studio and choose **Inspect** to see how the compiler translated your program. You can also run the artifact directly or use **Build As** to choose a destination.

If **Check** reports a missing semicolon with a suggested correction, select **Preview Quick Fix** in **Problems**. The preview shows the affected line before and after the insertion. Studio checks the project again after applying it.

### Example 3 — Debug a tournament

**Difficulty: Advanced**

Open the tournament folder as a workspace.

1. Open `main.flexx`.
2. Set a breakpoint inside the loop.
3. Start the debugger.
4. Continue execution until the breakpoint is reached.
5. Inspect the current team, score and loop index.
6. Step into the scoring function to observe its calculation.
7. Continue through the remaining teams.

The debugger makes it easier to understand why a program behaves in a particular way instead of relying entirely on print statements.

Use **F9** to toggle a breakpoint. The **Breakpoints** tab lists saved
breakpoints and identifies lines with no executable location in the
current debug session. **Call Stack** lets you select a frame and inspect
its variables and source. Debugging compiled and optimized artifacts
requires source mappings and the original files at the recorded paths.

**F5** continues a paused session. **F6** pauses or continues, **F10**
steps over, **F11** steps into, **Shift+F11** steps out, and **Shift+F5**
stops execution. **Restart** starts a fresh session, even while the current
program is paused or waiting for input. Hiding the debugger keeps the
session active. Closing it ends the session.

When the program requests input, enter one answer in **Debug Output**.
**Stop** and **Restart** remain available while the program waits. Clearing
debug output leaves execution and breakpoints in place.

### Terminal and REPL

Use **Start terminal** in the Terminal tab to open Bash in the workspace
directory. The terminal toolbar can clear scrollback, interrupt a command,
restart the shell, or close the session. With terminal focus, **Ctrl+C**
interrupts the foreground command. With editor focus, it copies selected text.

The **REPL** tab runs Flexx directly and keeps its own variables and
functions. Use `:help` for commands, `:reset` to clear definitions,
`:clear` to clear the display, and `:exit` to end the session. Use the
start control to open a fresh REPL. Imports and exports require a saved
Flexx program. Switching or hiding the panels preserves their sessions.

---

## How everything works together

Flexx is organized around a straightforward execution pipeline.

```text
Flexx Studio / Command line
             |
             v
        Flexx source
             |
             v
           Lexer
             |
             v
           Parser
             |
             v
     Semantic analysis
             |
             v
     Bytecode compiler
             |
             v
     Optional optimizer
             |
             v
      Virtual machine
             |
             v
       Program output
```

The language defines what you can write.

The compiler determines how those instructions become executable bytecode.

The virtual machine executes the bytecode.

Flexx Studio provides an environment where you can work with all of these components.

---

## Building and testing

### Build the compiler

```bash
dart pub get
bash scripts/build_compiler.sh
```

### Run compiler tests

```bash
dart analyze
dart test
```

### Build Flexx Studio

```bash
cd studio
flutter pub get
flutter build linux --release
```

### Run Studio tests

```bash
flutter analyze
flutter test
```

Return to the repository root to execute the combined audit:

```bash
bash scripts/audit.sh
```

The project includes tests covering language behaviour, compilation, bytecode validation, optimization, debugging and IDE functionality.

### Uninstall

From the repository root:

```bash
bash scripts/uninstall.sh
```

The uninstaller removes the user-level application installation while leaving your development projects intact.

---

## Project structure

```text
flexx/
├── bin/          Command-line entry points
├── lib/          Language, compiler and runtime
├── examples/     Example Flexx programs
├── test/         Compiler and runtime tests
├── tools/        Development and benchmarking tools
├── scripts/      Build and installation scripts
├── studio/      Flexx Studio desktop application
└── README.md
```

---

## Contributing

Flexx is a project for learning, experimenting and building.

Contributions that improve language correctness, documentation, performance, testing or developer experience are welcome.

When making changes, keep existing behaviour consistent and run the relevant tests before submitting them.

If you discover a problem, a small example that reproduces it is often the most useful starting point.

---

## Project status

Flexx is an independently developed programming language and development environment.

The language, compiler, virtual machine, optimizer and Linux desktop IDE are implemented, with automated regression coverage.

The project is intended for local programming, education and experimentation. Only run programs and compiled artifacts from sources you trust.

Other operating systems are not currently claimed as supported.

The project may evolve as new language features, compiler improvements and platform support are introduced.

---

## A final thought

A programming language is more than its syntax.

It is a collection of decisions about how people express ideas, how programs are understood and how those ideas eventually become instructions a computer can execute.

Flexx is an opportunity to explore that entire journey.

Start with a simple program, build something fun and see where your curiosity takes you.
