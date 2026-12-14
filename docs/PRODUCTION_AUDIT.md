# Flexx Production Audit Register

## Severity classification

| Severity | Definition |
|---|---|
| Critical | Data loss, security compromise or unusable application |
| High | Incorrect execution or failure of a core feature |
| Medium | Functional inconsistency or significant usability issue |
| Low | Minor usability, presentation or maintenance issue |

## Audit register

| ID | Component | Finding or investigation | Severity | Status |
|---|---|---|---|---|
| FLX-001 | Studio | Legacy window management API | Medium | Resolved in Linux runner |
| FLX-002 | Editor | Wrapped-line gutter alignment | Medium | Verified in editor geometry test |
| FLX-003 | Debugger | Breakpoint relocation after edits | Medium | Verified for unchanged lines across inserts and deletes |
| FLX-004 | Debugger | Interactive input handling | High | Verified through live debugger protocol |
| FLX-005 | Debugger | Process startup and shutdown races | High | Covered by debugger lifecycle regressions |
| FLX-006 | Editor | Mutation commands during debugging | High | Verified in editor mutation tests |
| FLX-007 | Editor | Unsaved document protection | High | Protected by save and close guards |
| FLX-008 | Filesystem | Atomic saves and external modifications | High | Verified in atomic-write and Studio integration tests |
| FLX-009 | Compiler | Numeric and collection edge cases | High | Investigate |
| FLX-010 | Modules | Import validation and diagnostic attribution | Medium | Verified for imported lexer, parser and semantic diagnostics |
| FLX-011 | Optimizer | Runtime semantic equivalence | High | Investigate |
| FLX-012 | Runtime | Resource exhaustion and recursion | High | Investigate |
| FLX-013 | Bytecode | Malformed artifact validation | High | Investigate |
| FLX-014 | Studio | Responsive layout across screen sizes | Medium | Covered by six viewport regressions |
| FLX-015 | Studio | Keyboard shortcut consistency | Medium | Covered by toolbar and shortcut integration |
| FLX-016 | Dependencies | Compatibility and maintenance assessment | Medium | Removed legacy window and PTY dependencies |
| FLX-017 | Terminal | Child process cleanup | High | Replaced the PTY transport and verified release restarts |
| FLX-018 | Studio | Session restoration and persistence races | Medium | Session snapshots and writes serialized |
| FLX-019 | Packaging | Installation and uninstallation reliability | High | Linux release built and user-level installation verified |
| FLX-020 | Documentation | Accuracy of language and IDE instructions | Medium | Updated Studio usage and supported limits |
| FLX-021 | Studio | Debugger and compiler operation coordination | High | Verified compiler cancellation and debugger operation guards |
| FLX-022 | Studio | Optimization cancellation and output safety | High | Verified output bounds and stale optimizer preview rejection |

## Release acceptance criteria

- No unresolved critical defects.
- No unresolved high-severity defects.
- Zero static analysis errors.
- Zero static analysis warnings.
- Complete automated regression suite passes.
- Source and bytecode execution parity verified.
- Optimized and unoptimized execution parity verified.
- Debugger lifecycle verified.
- Native filesystem dialogs verified.
- Installation and uninstallation verified.
- Documentation verified against actual functionality.
- Production desktop build verified.

## Build 10A.1 — Language Grammar Audit

Status: In progress

### Audit coverage

- Program structure and delimiter validation.
- Numeric expressions and operator precedence.
- String literals, escapes and comment handling.
- Variable declarations and assignment syntax.
- Function declarations and invocation.
- Collection syntax and indexing.
- Conditional statements and nested loops.
- Structured diagnostic accuracy.
- Source mapping and debugger compatibility.

### Regression test files

- test/audit/language_grammar_audit_test.dart
- test/audit/diagnostic_audit_test.dart
- test/audit/source_mapping_audit_test.dart

### Acceptance conditions

All supported grammar cases must execute correctly.
Malformed programs must produce controlled diagnostics.
Source positions must remain accurate.
No existing compiler or Studio regression may be introduced.

Findings must be investigated before marking this phase complete.

### Build 10A.1 — Final Result

Status: PASSED

- All 65 language, diagnostic and source mapping audit tests passed.
- Compiler static analysis passed.
- Complete compiler regression suite passed.
- All 88 Studio regression tests passed.
- Git diff validation passed.

Finding:
The nested function source mapping test incorrectly expected
line 4 instead of line 3. The test expectation was corrected.
No compiler implementation change was required.

## Build 10A.2 — Semantic Analysis Findings

### FLX-023 — Duplicate mutable variable declarations

Component: Semantic analyzer
Severity: High
Status: Open

Description:
The strict compiler accepts repeated mutable variable
declarations within the same lexical scope.

Reproduction:
Flexx {
    let value = 10;
    let value = 20;
}

Expected:
Reject compilation with diagnostic FLX4003.

Actual:
Compilation succeeds and returns bytecode.

Affected regression tests:
- rejects duplicate variable declarations
- reports duplicate declaration diagnostic

Resolution requirements:
- Reject duplicate declarations within the current lexical scope.
- Preserve ordinary mutable variable reassignment.
- Preserve legitimate nested scope shadowing.
- Preserve function parameter isolation.
- Preserve persistent REPL functionality.
- Preserve module initialization and namespace isolation.
- Pass all existing regression tests.

### FLX-024 — Flow-sensitive function arity validation

Component: Semantic analyzer
Severity: Medium
Status: Investigate

Observation:
Function arity metadata is invalidated when assignment
expressions are encountered during semantic analysis.

Assignments inside conditional branches and nested functions
may affect static metadata independently of runtime execution.

Investigation requirements:
- Validate conditionally reassigned function bindings.
- Validate function assignments inside closures.
- Validate runtime argument enforcement.
- Avoid rejecting valid dynamically typed programs.
- Preserve static argument diagnostics where provably correct.

### FLX-023 — Resolution verified

Status: Resolved

The semantic analyzer now rejects duplicate declarations
within the current lexical scope regardless of mutability.

Verification:
- All 30 semantic analysis audit tests passed.
- All 12 declaration integrity audit tests passed.
- Nested scope shadowing remains supported.
- Mutable assignment remains supported.
- Function declaration conflicts are rejected.
- Built-in PI protection is preserved.
- Static analysis reports no issues.

### Module isolation test correction

Private module access correctly produced StateError
with the message "Dictionary key not found: secret".

The original test incorrectly expected Exception.
The test was corrected to verify StateError and its message.

No runtime implementation change was required.

### Additional semantic investigation

- Deferred function calls after rebinding.
- Module namespace mutation protection.
- Exported mutable binding synchronization.
- Nested import and export validation.

Status: Investigative tests introduced.

### FLX-023 — Resolution verified

Status: Resolved

The semantic analyzer now rejects duplicate declarations
within the current lexical scope regardless of mutability.

Verification:
- All 30 semantic analysis audit tests passed.
- All 12 declaration integrity audit tests passed.
- Nested scope shadowing remains supported.
- Mutable assignment remains supported.
- Function declaration conflicts are rejected.
- Built-in PI protection is preserved.
- Static analysis reports no issues.

### Module isolation test correction

Private module access correctly produced StateError
with the message "Dictionary key not found: secret".

The original test incorrectly expected Exception.
The test was corrected to verify StateError and its message.

No runtime implementation change was required.

### Additional semantic investigation

- Deferred function calls after rebinding.
- Module namespace mutation protection.
- Exported mutable binding synchronization.
- Nested import and export validation.

Status: Investigative tests introduced.

## Build 10A.2 — Advanced Semantic Findings

### FLX-024 — Incorrect deferred function arity validation

Severity: High
Status: Corrective patch supplied

Mutable function references may be rebound before a
deferred function body executes. Static argument validation
must not assume that the original binding remains unchanged.

Resolution:
Defer mutable function arity checks inside function bodies
to runtime validation.

### FLX-025 — Unprotected module namespaces

Severity: High
Status: Open

Exported constants can be overwritten externally.
Arbitrary entries can also be inserted into imported
module namespaces.

Required resolution:
Introduce protected module namespaces with explicit
export visibility and mutation restrictions.

### FLX-026 — Stale exported mutable bindings

Severity: High
Status: Open

Exported mutable variables retain initialization-time
values after the underlying module variables change.

Required resolution:
Expose live exported bindings rather than copied values.

### FLX-027 — Invalid nested module declaration diagnostics

Severity: Medium
Status: Corrective patch supplied

Nested import and export declarations produce internal
UnsupportedError exceptions instead of Flexx diagnostics.

Required resolution:
Reject unsupported declaration locations through
structured diagnostics and consistent grammar validation.

## Build 10A.2 — Verified Resolution

Status: PASSED for targeted scenarios and complete regression.

Resolved findings:
- FLX-023: Duplicate mutable declarations.
- FLX-024: Deferred function call validation scenario.
- FLX-025: Unprotected module namespaces.
- FLX-026: Stale exported mutable bindings.
- FLX-027: Nested module declarations in strict compilation.

Verified regression baseline:
- Compiler and runtime: 495 tests passed.
- Studio: 88 tests passed.
- Combined: 583 tests passed.
- Compiler static analysis: No issues found.
- Git diff validation: Passed.

Architectural changes:
- Protected live module namespace runtime representation.
- Module namespace AST expression.
- Module namespace construction opcode.
- Bytecode format version 4.

Remaining investigations:
- Complete flow-sensitive function argument analysis.
- Imported diagnostic file attribution.
- Nested declaration validation in non-strict paths.
- Comprehensive historical bytecode compatibility.

## Build 10A.3A — Bytecode Flow Integrity

### FLX-028 — Missing bytecode control-flow verification

Component: Bytecode codec
Severity: High
Status: Corrective implementation supplied

Finding:
Structural operand validation does not independently establish
operand stack integrity or consistent lexical scope transitions.

Resolution:
Introduce abstract interpretation of reachable instruction
paths, tracking operand stack depth and lexical scope depth.

Validation coverage:
- Stack underflow.
- Invalid collection construction.
- Insufficient function call operands.
- Invalid lexical scope exits.
- Inconsistent branch merge states.
- Stack growth across loop back edges.
- Scope growth across loop back edges.
- Valid compiler-generated instruction sequences.
- Optimized bytecode compatibility.
- Legacy artifact compatibility.

### FLX-011 — Optimizer semantic equivalence

Status: Expanded regression coverage

Additional tests investigate:
- Evaluation order.
- Floating-point behaviour.
- Runtime errors.
- Function side effects.
- Short-circuit evaluation.
- Mutable closures.
- Collection identity.
- Loop control.
- Artifact serialization.

Final resolution remains subject to complete regression validation.

## Build 10A.3B — Advanced Compiler Correctness

### Build 10A.3A validation

Status: Passed according to local regression confirmation.

### FLX-029 — Execution context validation

Component: Bytecode verifier
Severity: High
Status: Corrective implementation supplied

Resolution:
- Reject top-level return instructions.
- Reject reachable HALT inside function bodies.
- Enforce function return stack integrity.
- Reject main-program termination with unclosed scopes.
- Preserve valid nested returns and unreachable terminators.

### FLX-030 — Bytecode version integrity

Component: Bytecode codec
Severity: Medium
Status: Corrective implementation supplied

Resolution:
- Require integer artifact version declarations.
- Reject invalid and unsupported versions.
- Require format version 4 for buildModuleNamespace.
- Preserve supported legacy artifact decoding.

### FLX-031 — Execution stability

Component: Virtual machine and optimizer
Severity: High
Status: Regression investigation

Coverage:
- VM recovery after runtime failures.
- Repeated optimization stability.
- Artifact serialization stability.
- Independent execution environments.
- Independent closure state.
- Numeric edge cases.
- Observable side effects.

New regression suites:
- advanced_bytecode_audit_test.dart
- execution_stability_audit_test.dart

Final resolution requires complete regression validation.

## Build 10A.3 and 10A.4 — Compiler and Runtime Integrity

Status: Passed following local regression validation.

Completed:
- Bytecode structural and control-flow verification.
- Operand stack integrity validation.
- Execution context validation.
- Bytecode version enforcement.
- Historical artifact execution coverage.
- Optimizer semantic equivalence coverage.
- Runtime arithmetic and collection validation.
- Unicode string indexing validation.
- Function execution and recursion limit validation.
- Standard library regression coverage.
- Reduced string indexing allocation overhead.

Performance:
String indexing uses incremental Unicode rune traversal
instead of constructing a complete temporary rune list.

Measured benchmark results are retained separately.

Compatibility:
Bytecode format remains version 4.
Supported historical artifacts remain readable.
Debugger protocol remains unchanged.

## Build 10A.5-6 — CLI, REPL and Debugger

Status: Validation pending.

CLI audit:
- Command argument validation.
- Error exit codes.
- Source compilation.
- Artifact execution and inspection.
- Optimizer report serialization.
- Output path handling.
- Source overwrite protection.

REPL audit:
- Persistent runtime bindings.
- Function and closure persistence.
- Constant protection.
- Collection mutation.
- Syntax and runtime error recovery.
- Session reset and isolation.

Debugger audit:
- Normal execution equivalence.
- Runtime failure reporting.
- VM recovery.
- Concurrent execution protection.
- Stop at entry.
- Infinite loop interruption.
- Optimized bytecode execution.

New regression coverage:
- 17 CLI integration tests.
- 15 REPL reliability tests.
- 8 debugger lifecycle tests.

Pending protocol investigations:
- Malformed JSON commands.
- Debugger input delivery.
- Process termination races.
- Bounded output handling.
- Interactive debugger session recovery.

These investigations must be resolved before production release.

## Studio final functional audit

The Studio integration suite drives the normal shell callbacks and shortcuts
against a freshly built Flexx executable. The native dialog return values
are supplied by the test harness. The independent Linux acceptance run
launches the installed desktop entry and exercises the GTK selection dialogs.

| Area | Correction and evidence |
|---|---|
| Check and Quick Fix | Compiler tokens retain source file identity through module resolution. Only a semicolon at a recognized statement boundary offers a preview. The Studio workflow test applies it and reruns Check. |
| Run, Build and Inspect | Compiler actions reserve the active document before preparation. Stop cancels preparation and running processes. Build As uses a native destination chooser and existing outputs require confirmation. Inspection identifies its input and reports truncation when the display limit is reached. |
| Visual debugging | The protocol waits cooperatively for input, with Stop and EOF accepted during the wait. Studio locks source mutations, follows mapped lines, and stops when a monitored source changes on disk. |
| Optimizer | The compiler identifies the input behind a report and checks it again before saving. Compiler subprocesses enforce time and output limits. |
| Files and session | Writes to the same canonical destination are serialized and compare the expected content before replacement. Workspace, tabs, theme, fonts and breakpoints share a serialized preferences writer. |
| Linux lifecycle | Studio handles cancellable window exits through Flutter’s application lifecycle. GTK owns the terminal PTY descriptors and child watches. Terminal and REPL keep their sessions across panel visibility changes. Workspace changes close the old sessions. |

The consolidated compiler and Studio runs passed 694 and 127 tests
respectively. Formatting, static analysis, the three README examples and
the Linux x86-64 release build passed. The staged-content checks for the
implementation checkpoints reported no credential matches.

The installed application ran Check, Run and Build from a workspace opened
with the GTK chooser. A debugger session stepped and stopped after resizing
to 640 × 480. The installed window was exercised at 640 × 480, 800 × 600,
1024 × 768, 1280 × 720, 1440 × 900 and 1920 × 1080. Terminal command output
and PTY descriptor counts were checked in the release application. The
local acceptance report records which additional desktop cases were verified
and which require a manual pass.

The installed dirty-window check verified that Cancel kept the editor open
and preserved the original file. Save All and Close wrote the modified file
before exit. The Studio integration suite covers the same lifecycle callback.


## Cycle 2 debugger, terminal and process coordination

| Area | Corrective coverage |
|---|---|
| Debugger stepping | Statement columns distinguish operations on one line. Regression tests exercise nested calls, optimized imported functions, recursive frames and captured values. |
| Input and restart | Studio accepts one answer per prompt. Protocol replies carry request identity and old responses cannot resume a replacement session. |
| Breakpoints | Preferences merge changes made during restoration. Mapped lines distinguish verified breakpoints from lines with no executable instruction. |
| Inspection | Snapshots bound frame, binding, operand and value previews. Frame selection and panel visibility preserve inspection context during resizing. |
| Terminal | Native terminal events and writes use session identity. Child watches start with the PTY, output drains before the exit event, and terminal display updates are batched. |
| REPL | Each REPL owns a separate PTY and launches Flexx directly. Unsupported module declarations explain how to run them from a saved file. |
| Shutdown | Cancelling exit preserves active operations. Confirmed exit cancels the optimizer and cleans up the debugger, compiler and PTYs. |

Cycle 2 validation passed 698 compiler/runtime tests and 133 Studio tests.
The Linux release passed desktop checks for optimized tournament debugging,
sequential debugger input, Stop while waiting, and fresh input after
restart. Native terminal stress completed 50 start/close cycles and 50
restarts. The final close left zero PTY masters and zero direct children.
Installed Cancel, Save All and Close, and Discard and Close were checked
with a live REPL and a shell running a foreground command.
