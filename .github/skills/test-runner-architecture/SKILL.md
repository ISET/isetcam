---
name: test-runner-architecture
description: Use when modifying the shared ieRunTutorialExampleTests engine, changing the canonical run-record/checkpoint schema, adding a thin tutorial/example test wrapper for a new repository (e.g. an ISET3D wrapper), or changing ieTestReport internals. Not for ordinary day-to-day test running — see testing-workflow for that.
---

# Tutorial and Example Test Architecture

## Purpose

ISET repositories run tutorials and examples as smoke tests with one shared
architecture. The architecture must:

- use the same return value and checkpoint format in every repository;
- survive MATLAB termination with a readable checkpoint;
- isolate scripts so figures, variables, and ISET session data do not
  accumulate;
- support explicit file skips through `% SkipFile`, and scripts that run
  only in full mode through `% SkipUnlessFull`;
- produce one report format through `ieTestReport`; and
- require only thin repository-specific entry points.

ISETCam owns the shared implementation because ISETBio, ISET3D, and related
repositories already depend on ISETCam.

## Entry Points

The four entry points are:

- `ieTutorialTest`
- `ieExampleTest`
- `isetbioTutorialTest`
- `isetbioExampleTest`

All four entry points are thin configuration wrappers over the shared
`ieRunTutorialExampleTests` engine. They return the same canonical run
record, and `checkpoint.mat` contains that identical record.

`ieTestReport` accepts MATLAB unit-test results, a canonical run record, a
checkpoint file, or a run directory. Temporary adapters remain for
checkpoints and result arrays created by the pre-engine runners.

## Public Interface

### Shared execution engine

ISETCam provides one public execution function:

```matlab
run = ieRunTutorialExampleTests(config)
run = ieRunTutorialExampleTests(config,name,value,...)
```

The name-value pairs are the wrappers' public options, described under
"Thin repository wrappers". The engine parses them so the wrappers do not
each carry a parser.

`config` is a scalar struct with these required fields:

| Field            | Meaning                                                |
| ---------------- | ------------------------------------------------------ |
| `repositoryName` | Display name such as `ISETCam`, `ISETBio`, or `ISET3D` |
| `repositoryRoot` | Absolute repository root                               |
| `suiteKind`      | `tutorials` or `examples`                              |
| `runnerName`     | Public wrapper name                                    |

Optional fields are:

| Field                | Default     | Meaning                                    |
| -------------------- | ----------- | ------------------------------------------ |
| `selector`           | `''`        | One file name or relative/full path to run |
| `start`              | `''`        | First selected file to run                 |
| `mode`               | `'core'`    | `'core'` or `'full'`; see Skipping         |
| `visible`            | see text    | Show figures; see Figure visibility        |
| `skipPathPatterns`   | `{}`        | Repository-specific path exclusions        |
| `conditionalSkipFcn` | `[]`        | Optional function returning a skip reason  |
| `setupFcn`           | `[]`        | Repository-specific path/dependency setup  |

The engine supplies common defaults for discovery, option parsing, the skip
markers, logging,
cleanup, error capture, and reporting. Repository wrappers must not copy the
engine's helper functions.

### Thin repository wrappers

Each repository keeps two small public entry points in its top-level
`validate/` directory:

```matlab
function run = isetbioExampleTest(varargin)
config = struct();
config.repositoryName = 'ISETBio';
config.repositoryRoot = isetbioRootPath;
config.suiteKind = 'examples';
config.runnerName = mfilename;
config.skipPathPatterns = {'library'};

run = ieRunTutorialExampleTests(config,varargin{:});
end
```

ISETCam uses `ieTutorialTest` and `ieExampleTest`. Other repositories use
`<repository>TutorialTest` and `<repository>ExampleTest`.

The public wrappers pass their arguments to the engine, which accepts these
name-value pairs:

```matlab
repositoryTutorialTest('selection','t_oneTutorial')
repositoryTutorialTest('start','t_firstTutorialToRun')
repositoryTutorialTest('mode','full')
repositoryTutorialTest('mode','full','start','t_firstTutorialToRun')
repositoryTutorialTest('visible',true)
```

With no arguments, a wrapper runs the complete suite in core mode.
`selection` runs only the named file, while `start` runs the named file and
all subsequent files in the deterministically sorted plan. `selection` and
`start` cannot be combined with each other. `mode` is `'core'` or `'full'`
and can be combined with either. `visible` can be combined with any option;
it defaults to `true` with `selection` and `false` otherwise.

Option errors use the wrapper's name as the identifier prefix, for example
`isetbioTutorialTest:InvalidOption`, `:InvalidInput`, `:InvalidMode`, and
`:InvalidVisible`.

## Canonical Run Record

The function return value and the contents of `checkpoint.mat` are the same
versioned `run` struct, so completed and interrupted runs report
identically.

Required top-level fields:

```text
schemaVersion
repositoryName
repositoryRoot
suiteKind
runnerName
targetDir
selector
start
mode                  % core or full
visible               % false when figure windows were not shown
state                 % Running or Completed
startedAt
lastEventAt
finishedAt
plannedFiles
currentIndex
currentFile
results
runDir
checkpointFile
progressFile
```

`results` is a struct array with this contract:

```text
file
status                % Passed, Failed, or Skipped
error                 % compact error text for Failed, otherwise empty
startedAt
finishedAt
durationSeconds
```

If MATLAB terminates, `state` remains `Running`. `ieTestReport` interprets
the difference between `plannedFiles` and `results` as unfinished work and
reports `currentFile` as the last active file.

Increment `schemaVersion` only for incompatible checkpoint changes.
`ieTestReport` should give a clear error for unsupported future versions.

## Discovery and Selection

- Recursively discover `t_*.m` and `s_*.m` below the target directory.
- Sort by normalized relative path for deterministic execution.
- Do not execute `.mlx` files. Plain-text Live Code `.m` is the canonical
  source, and executing `.mlx` introduces name-shadowing and renderer
  crashes.
- A selector may be a bare stem, file name, relative path, or full path.
- `start` accepts the same forms and trims the selected plan so execution
  begins with that file.
- Duplicate stems are configuration errors and should be reported before the
  run begins.

## Skipping

The common source marker is:

```matlab
% SkipFile
```

The engine may continue recognizing `% UTTBSkip` during migration, but new
files must use `% SkipFile`.

A script that should run only in full mode carries this marker instead:

```matlab
% SkipUnlessFull
```

It is skipped in core mode, the default, and run in full mode. It is also
run in core mode when it is named with `selection`, since naming a script
is a request to run it. `% SkipFile` is not overridden by `selection` or by
full mode. This parallels the `FullOnly` filename convention of the unit
tests, but uses a source marker so scripts that others call by name are not
renamed.

Skip decisions occur in this order:

1. common path exclusions;
2. repository `skipPathPatterns`;
3. `% SkipFile` source marker;
4. `% SkipUnlessFull` source marker, in core mode without `selection`; and
5. `conditionalSkipFcn` for environment-dependent cases.

Path exclusions take precedence over both markers and both modes. A script
under an excluded directory is never run by the smoke runners.

A skipped result should eventually include a machine-readable reason. Until
that field is added, place the reason in nearby source comments and the
progress log.

## Script Isolation and Cleanup

Each script runs from its own directory inside a helper function workspace.
The engine performs the same lifecycle before and after every script:

1. set `wait bar` off;
2. set `init clear` true;
3. call `ieInit` to close figures and reset `vcSESSION`;
4. execute the script and capture errors;
5. call `ieInit` again; and
6. flush pending graphics events.

Tutorial/example smoke runs should start in a dedicated MATLAB session
because `ieInit` intentionally closes figures. Preferences changed by the
engine are restored when the complete run exits normally.

No script may depend on variables or ISET objects created by an earlier
script.

### Figure visibility

`visible` defaults to `false`, except that it defaults to `true` when
`selection` names a script, because someone checking one script expects to
see its figures. An explicit `visible` value always wins.

With `visible` false no figure or app window appears during a run, so it
does not take the keyboard focus from other work. The engine:

1. validates the options and selects the files in the calling session, so
   selection errors are raised there;
2. saves the config, the MATLAB path, and the current folder to a temporary
   MAT-file;
3. starts a second MATLAB with `-noFigureWindows -batch`, which restores the
   path and folder and calls the engine with the saved config;
4. shows that process's output in the calling session; and
5. loads the run record from the second process's `checkpoint.mat` and
   returns it.

The engine sets the internal config fields `childProcess` and `runDirFile`
for the second process. Wrappers and callers must not set them. Function
handles in the config are saved and reloaded, so they must refer to
functions on the path.

If the calling session was itself started with `-noFigureWindows`, the
scripts run there and no second process is started. With `'visible',true`
the scripts run in the calling session and figures appear.

Do not try to hide figures inside the session. Setting
`DefaultFigureVisible` to `'off'` is not enough, because the ISET app
windows (`sceneWindow`, `oiWindow`, `sensorWindow`, `ipWindow`) and
`figure(h)` set `Visible` on. Turning the property back off from a listener
leaves the window on screen while the property reads `'off'`. This was
measured on macOS with R2026a by sampling the on-screen window list.

Consequences of the second process:

- it adds MATLAB start-up time, some seconds, to each run;
- script variables are not in the calling session, so debug with
  `'visible',true`;
- a script that crashes MATLAB stops only the second process, and the
  engine returns the partial run record with a warning; and
- a script must not depend on its figures being displayed.

## Durable Progress and Crash Recovery

Create one run directory below `<repositoryRoot>/local` containing:

```text
checkpoint.mat
progress.log
planned-files.txt
```

Update the checkpoint:

- before the first script;
- immediately before each script;
- immediately after each pass, failure, or skip; and
- after normal run completion.

Write checkpoints atomically: save a temporary MAT file in the run
directory, then rename it to `checkpoint.mat`. A crash must not leave the
only checkpoint partially written.

Scripts run in one MATLAB process: the calling session, or by default the
second process described under Figure visibility. A later execution mode
may launch one MATLAB process per file so a renderer/native crash does not
stop the remaining suite. The canonical run record and report interface
must not change when this mode is added.

## Reporting

`ieTestReport` remains the single display function for:

1. MATLAB `TestResult` arrays from unit tests;
2. an in-memory tutorial/example `run` struct; and
3. a checkpoint file or containing run directory.

Examples:

```matlab
ieTestReport(run)
ieTestReport(run,'List',{'failed','skipped'})
ieTestReport('/path/to/checkpoint.mat','List','all')
```

For script suites the default report prints counts for planned, completed,
passed, failed, skipped, and unfinished files. Requested lists may include
passed, failed, and skipped files; failed lists include compact error text.

Runners should call `ieTestReport(run)` after normal completion instead of
maintaining their own summary printer.

## Shared Implementation Location

The shared engine, reporter, public runners, and focused infrastructure
tests live in ISETCam's top-level `validate/` directory. The implementation
uses one public engine plus local helpers rather than many small public
utilities. Keep `ieTestReport` public.

## Validation Contract

ISETCam maintains tests for the shared engine using temporary synthetic
repositories and scripts. Cover:

- pass, failure, and `% SkipFile` results;
- `% SkipUnlessFull` in core mode, in full mode, and with `selection`;
- option parsing and its error identifiers;
- deterministic discovery and selector matching;
- duplicate-name rejection;
- before/after state isolation;
- the default run in a second process without figure windows;
- atomic checkpoint updates;
- interrupted checkpoint reporting;
- passed/failed/skipped file lists; and
- compatibility with MATLAB unit-test reporting.

Every repository adds a small contract test asserting that both wrappers
return the canonical schema. Repository tests should not duplicate engine
unit tests.

## Extension Plan

### Additional repositories — ready for adoption

1. Add the two thin wrappers to ISET3D.
2. Supply only repository-specific skips and setup hooks.
3. Add wrapper schema contract tests.
4. Document the commands in that repository's shared agent instructions.

### Optional process isolation and resume — future

1. Add per-script process isolation for suites vulnerable to native graphics
   crashes.
2. Add resume-from-checkpoint using unfinished planned files.
3. Keep the run schema and `ieTestReport` interface unchanged.

## Acceptance Criteria

The architecture is complete when:

- all repositories use one ISETCam execution engine;
- repository wrappers contain configuration, not copied runner logic;
- normal returns and checkpoints contain the same versioned run record;
- `ieTestReport` is the only summary/list implementation;
- `.mlx` files are not executed by smoke runners;
- state is reset between every script;
- interrupted runs are readable without a MATLAB return value; and
- adding a repository requires only two thin wrappers and configuration
  tests.
