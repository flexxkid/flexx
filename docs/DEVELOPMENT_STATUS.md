# Flexx Development Status

## Current baseline

- Compiler version: 0.8.0-dev
- Studio version: 0.4.0-dev
- Bytecode format: 4
- Debugger protocol: 1
- Development stage: Linux release acceptance
- Primary supported desktop platform: Linux

## Completed development milestones

| Build | Deliverable | Status |
|---|---|---|
| MVP | Lexer, parser, interpreter, compiler and VM | Implemented |
| 01 | Developer toolchain and structured diagnostics | Implemented |
| 02 | Standalone compiler and bytecode artifacts | Implemented |
| 03 | Functions, closures and runtime library | Implemented |
| 04 | Collections and mathematical standard library | Implemented |
| 05A | Advanced control flow | Implemented |
| 05B | Semantic analysis and modules | Implemented |
| 06 | Flexx Studio foundation | Implemented |
| 07 | Compiler and terminal integration | Implemented |
| 08A | Native filesystem dialogs | Implemented |
| 08B | Editor productivity and session persistence | Implemented |
| 09A | Persistent interactive REPL | Implemented |
| 09B | Source-level compiler debugger | Implemented |
| 09C | Visual debugger and editor integration | Implemented |
| 09D | Multi-pass optimizer and Studio dashboard | Implemented |

Implementation status does not imply production readiness.

## Remaining milestones

| Build | Deliverable | Status |
|---|---|---|
| 10A | Functionality and logical audit | Corrections implemented, acceptance tracked in the audit register |
| 10B | Security, reliability and performance audit | Targeted regressions added, acceptance tracked in the audit register |
| 10C | Documentation and developer guides | Studio workflows updated |
| 10D | Installation, packaging and distribution | Linux release acceptance tracked in the audit register |

## Measured optimization benchmark

- Original instructions: 72
- Optimized instructions: 54
- Instruction reduction: 25.00%
- Constant pool reduction: 50.00%
- Artifact size reduction: 28.86%
- Median normal execution: 130.336 milliseconds
- Median optimized execution: 98.583 milliseconds
- Measured execution speedup: 1.322x
- Output parity: PASS

These measurements apply to the recorded benchmark workload.

## Known technical debt

- Breakpoints in deleted or extensively rewritten source lines require manual placement.
- Terminal jobs deliberately detached into their own Linux session can outlive Studio.
- Historical artifacts without source mappings cannot be debugged at source level.
- Cross-platform distribution validation.

## Development policy

All subsequent changes must preserve existing language behaviour,
bytecode compatibility, native filesystem dialogs and established
Studio functionality.

Major feature development is frozen pending the production audit.

Every milestone must include static analysis, automated regression
testing and appropriate manual acceptance testing before release.

## Module namespace semantics

Introduced during Build 10A.2.

- Module namespaces expose explicitly exported declarations.
- Namespace bindings are read-only to importing programs.
- Exported variables are resolved from their current environment.
- Internal module state can be modified through exported functions.
- Multiple aliases share the same initialized module instance.
- Private declarations are not accessible through the namespace.
- Ordinary dictionaries remain mutable.
- Namespace protection is shallow rather than deeply immutable.

## Bytecode compatibility

Current bytecode format: 4.

The decoder continues supporting versions 1, 2 and 3.

Version 4 introduces the buildModuleNamespace instruction
for protected live module exports.

Older compiled module artifacts retain their original
snapshot-based export behaviour. Recompile the original
source to obtain live namespace semantics.


## Cycle 2 debugger and process coordination

- Debugger restart replaces the active subprocess and its input state.
- Breakpoints retain canonical file identity and indicate unmapped lines.
- Same-line stepping uses statement columns. Recursive frames retain their
  own variables and parameter labels. Large inspection previews are bounded.
- Terminal and REPL sessions remain independent and survive panel visibility
  changes. Bash starts when requested. Flexx REPL starts the resolved compiler
  directly.
- Compiler and optimizer cancellation take precedence over late discovery.
  Native exit confirmation preserves unsaved work and cleans up active sessions
  after the user confirms.
