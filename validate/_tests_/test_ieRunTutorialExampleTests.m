function tests = test_ieRunTutorialExampleTests()
tests = functiontests(localfunctions);
end

function testCanonicalRunAndCheckpoint(~)
%% Synthetic scripts exercise pass, failure, skip, and atomic checkpointing.

repoRoot = tempname;
tutorialDir = fullfile(repoRoot,'tutorials');
mkdir(tutorialDir);
cleanupObj = onCleanup(@() rmdir(repoRoot,'s'));

localWriteFile(fullfile(tutorialDir,'t_pass.m'),'value = 1;');
localWriteFile(fullfile(tutorialDir,'t_fail.m'), ...
    'error(''synthetic:expected'',''expected failure'');');
localWriteFile(fullfile(tutorialDir,'t_skip.m'), ...
    sprintf('%% SkipFile\nvalue = 2;'));
localWriteFile(fullfile(tutorialDir,'t_skip_compact.m'), ...
    sprintf('%%SkipFile\nvalue = 3;'));
localWriteFile(fullfile(tutorialDir,'t_skip_spaced.m'), ...
    sprintf('  %%  SkipFile  reason\nvalue = 4;'));
localWriteFile(fullfile(tutorialDir,'t_skip_legacy.m'), ...
    sprintf('%%  UTTBSkip\nvalue = 5;'));
localWriteFile(fullfile(tutorialDir,'t_not_skip.m'), ...
    sprintf('%% SkipFilename is not a marker\nvalue = 6;'));
localWriteFile(fullfile(tutorialDir,'t_ignored.mlx'),'not a MATLAB script');

config = struct();
config.repositoryName = 'Synthetic';
config.repositoryRoot = repoRoot;
config.suiteKind = 'tutorials';
config.runnerName = 'syntheticTutorialsTest';
config.visible = true; %#ok<STRNU>

reportText = evalc('runRecord = ieRunTutorialExampleTests(config);');

assert(runRecord.schemaVersion == 1);
assert(strcmp(runRecord.state,'Completed'));
assert(numel(runRecord.plannedFiles) == 7);
assert(numel(runRecord.results) == 7);
assert(sum(strcmp({runRecord.results.status},'Passed')) == 2);
assert(sum(strcmp({runRecord.results.status},'Failed')) == 1);
assert(sum(strcmp({runRecord.results.status},'Skipped')) == 4);
assert(all(isfield(runRecord.results, ...
    {'file','status','error','startedAt','finishedAt','durationSeconds'})));
assert(isfile(runRecord.checkpointFile));
assert(isfile(runRecord.progressFile));
assert(contains(reportText,'Total Failed:'));

checkpoint = load(runRecord.checkpointFile,'run');
assert(isequal(checkpoint.run,runRecord));
checkpointSummary = ieTestReport(runRecord.checkpointFile,'List','all');
assert(checkpointSummary.passed == 2);
assert(checkpointSummary.failed == 1);
assert(checkpointSummary.skipped == 4);
temporaryCheckpoints = dir(fullfile(runRecord.runDir,'*.mat'));
assert(isscalar(temporaryCheckpoints));

end

function testUnderDevelopmentFilesAreNotPlanned(~)
%% Files below underDevelopment are excluded from the run plan entirely.

repoRoot = tempname;
tutorialDir = fullfile(repoRoot,'tutorials');
developmentDir = fullfile(tutorialDir,'underDevelopment');
mkdir(developmentDir);
cleanupObj = onCleanup(@() rmdir(repoRoot,'s'));
localWriteFile(fullfile(tutorialDir,'t_visible.m'),'value = 1;');
localWriteFile(fullfile(developmentDir,'t_hidden.m'), ...
    'error(''synthetic:hidden'',''should not run'');');
localWriteFile(fullfile(developmentDir,'s_hidden.m'), ...
    'error(''synthetic:hidden'',''should not run'');');
localWriteFile(fullfile(developmentDir,'t_visible.m'), ...
    'error(''synthetic:duplicate'',''should not be considered'');');

config = struct('repositoryName','Synthetic', ...
    'repositoryRoot',repoRoot,'suiteKind','tutorials', ...
    'runnerName','syntheticTutorialsTest','visible',true);
runRecord = ieRunTutorialExampleTests(config);
assert(isscalar(runRecord.plannedFiles));
assert(endsWith(runRecord.plannedFiles{1},'t_visible.m'));
assert(strcmp(runRecord.results.status,'Passed'));

end

function testSelectorAndDuplicateDetection(~)
%% Selection is deterministic and duplicate stems fail before execution.

repoRoot = tempname;
tutorialDir = fullfile(repoRoot,'tutorials');
mkdir(fullfile(tutorialDir,'one'));
mkdir(fullfile(tutorialDir,'two'));
cleanupObj = onCleanup(@() rmdir(repoRoot,'s'));
localWriteFile(fullfile(tutorialDir,'one','t_unique.m'),'value = 1;');

config = struct('repositoryName','Synthetic', ...
    'repositoryRoot',repoRoot,'suiteKind','tutorials', ...
    'runnerName','syntheticTutorialsTest','visible',true,'selector','t_unique');
runRecord = ieRunTutorialExampleTests(config);
assert(isscalar(runRecord.plannedFiles));

localWriteFile(fullfile(tutorialDir,'two','t_unique.m'),'value = 2;');
didError = false;
try
    ieRunTutorialExampleTests(config);
catch exception
    didError = strcmp(exception.identifier, ...
        'ieRunTutorialExampleTests:DuplicateStem');
end
assert(didError);

end

function testStart(~)
%% start resumes a deterministic plan at the requested file.

repoRoot = tempname;
tutorialDir = fullfile(repoRoot,'tutorials');
mkdir(tutorialDir);
cleanupObj = onCleanup(@() rmdir(repoRoot,'s'));
localWriteFile(fullfile(tutorialDir,'t_alpha.m'),'value = 1;');
localWriteFile(fullfile(tutorialDir,'t_beta.m'),'value = 2;');
localWriteFile(fullfile(tutorialDir,'t_gamma.m'),'value = 3;');

config = struct('repositoryName','Synthetic', ...
    'repositoryRoot',repoRoot,'suiteKind','tutorials', ...
    'runnerName','syntheticTutorialsTest','visible',true,'start','t_beta');
runRecord = ieRunTutorialExampleTests(config);
assert(numel(runRecord.plannedFiles) == 2);
assert(endsWith(runRecord.plannedFiles{1},'t_beta.m'));
assert(endsWith(runRecord.plannedFiles{2},'t_gamma.m'));
assert(strcmp(runRecord.start,'t_beta'));

config.start = 't_missing';
didError = false;
try
    ieRunTutorialExampleTests(config);
catch exception
    didError = strcmp(exception.identifier, ...
        'ieRunTutorialExampleTests:NoStartMatch');
end
assert(didError);

end

function testSkipUnlessFullMarker(~)
%% % SkipUnlessFull skips in core mode, runs in full mode or when selected.

repoRoot = tempname;
tutorialDir = fullfile(repoRoot,'tutorials');
excludedDir = fullfile(tutorialDir,'development');
mkdir(excludedDir);
cleanupObj = onCleanup(@() rmdir(repoRoot,'s'));
localWriteFile(fullfile(tutorialDir,'t_always.m'),'value = 1;');
localWriteFile(fullfile(tutorialDir,'t_full.m'), ...
    sprintf('%% SkipUnlessFull\nvalue = 2;'));
localWriteFile(fullfile(tutorialDir,'t_never.m'), ...
    sprintf('%% SkipFile\nvalue = 3;'));
localWriteFile(fullfile(tutorialDir,'t_not_marker.m'), ...
    sprintf('%% SkipUnlessFullyLoaded is not a marker\nvalue = 4;'));
localWriteFile(fullfile(excludedDir,'t_excluded.m'), ...
    sprintf('%% SkipUnlessFull\nvalue = 5;'));

config = struct('repositoryName','Synthetic', ...
    'repositoryRoot',repoRoot,'suiteKind','tutorials', ...
    'runnerName','syntheticTutorialsTest','visible',true);

% Core is the default: the marked file is skipped.
runRecord = ieRunTutorialExampleTests(config);
assert(strcmp(runRecord.mode,'core'));
assert(isequal(localStatusOf(runRecord,'t_always'),'Passed'));
assert(isequal(localStatusOf(runRecord,'t_full'),'Skipped'));
assert(isequal(localStatusOf(runRecord,'t_never'),'Skipped'));
assert(isequal(localStatusOf(runRecord,'t_not_marker'),'Passed'));
assert(isequal(localStatusOf(runRecord,'t_excluded'),'Skipped'));

% Full mode runs the marked file. % SkipFile and path exclusions hold.
runRecord = ieRunTutorialExampleTests(config,'mode','Full');
assert(strcmp(runRecord.mode,'full'));
assert(isequal(localStatusOf(runRecord,'t_full'),'Passed'));
assert(isequal(localStatusOf(runRecord,'t_never'),'Skipped'));
assert(isequal(localStatusOf(runRecord,'t_excluded'),'Skipped'));

% The config field is equivalent to the option.
config.mode = 'full';
runRecord = ieRunTutorialExampleTests(config);
assert(isequal(localStatusOf(runRecord,'t_full'),'Passed'));
config = rmfield(config,'mode');

% Naming a marked file runs it in core mode, but not a % SkipFile file.
runRecord = ieRunTutorialExampleTests(config,'selection','t_full');
assert(strcmp(runRecord.results.status,'Passed'));
runRecord = ieRunTutorialExampleTests(config,'selection','t_never');
assert(strcmp(runRecord.results.status,'Skipped'));

% 'start' does not override the marker; 'mode' combines with it.
runRecord = ieRunTutorialExampleTests(config,'start','t_full');
assert(isequal(localStatusOf(runRecord,'t_full'),'Skipped'));
runRecord = ieRunTutorialExampleTests(config,'start','t_full','mode','full');
assert(isequal(localStatusOf(runRecord,'t_full'),'Passed'));
assert(isempty(localStatusOf(runRecord,'t_always')));

end

function testInvisibleRunUsesSecondProcess(~)
%% By default the scripts run in a MATLAB process without figure windows.

repoRoot = tempname;
tutorialDir = fullfile(repoRoot,'tutorials');
mkdir(tutorialDir);
cleanupObj = onCleanup(@() rmdir(repoRoot,'s'));
% Scripts run from their own directory, so this file lands in tutorialDir.
localWriteFile(fullfile(tutorialDir,'t_figure.m'),sprintf([ ...
    'f = figure; f.Visible = ''on''; figure(f);\n' ...
    'fid = fopen(''shown.txt'',''w'');\n' ...
    'fprintf(fid,''%%d'',matlab.ui.internal.isFigureShowEnabled);\n' ...
    'fclose(fid);']));
localWriteFile(fullfile(tutorialDir,'t_fail.m'), ...
    'error(''synthetic:expected'',''expected failure'');');

config = struct('repositoryName','Synthetic', ...
    'repositoryRoot',repoRoot,'suiteKind','tutorials', ...
    'runnerName','syntheticTutorialsTest', ...
    'conditionalSkipFcn',@localNeverSkip);
runRecord = ieRunTutorialExampleTests(config);

assert(strcmp(runRecord.state,'Completed'));
assert(~runRecord.visible);
assert(isequal(localStatusOf(runRecord,'t_figure'),'Passed'));
assert(isequal(localStatusOf(runRecord,'t_fail'),'Failed'));
assert(isfile(runRecord.checkpointFile));
assert(strcmp(strtrim(fileread(fullfile(tutorialDir,'shown.txt'))),'0'));

% With 'selection' the default is a visible run in this session. The
% selected script creates no figure.
localWriteFile(fullfile(tutorialDir,'t_plain.m'),'value = 1;');
runRecord = ieRunTutorialExampleTests(config,'selection','t_plain');
assert(runRecord.visible);
assert(strcmp(runRecord.results.status,'Passed'));

% Selection errors are raised here, not in the second process.
assert(localErrorIs(@() ieRunTutorialExampleTests(config,'start','t_missing'), ...
    'ieRunTutorialExampleTests:NoStartMatch'));

end

function reason = localNeverSkip(~)
%% A function handle in config must survive the move to a second process.

reason = '';

end

function testOptionErrors(~)
%% Bad options fail before a run starts, under the wrapper's name.

repoRoot = tempname;
mkdir(fullfile(repoRoot,'tutorials'));
cleanupObj = onCleanup(@() rmdir(repoRoot,'s'));
config = struct('repositoryName','Synthetic', ...
    'repositoryRoot',repoRoot,'suiteKind','tutorials', ...
    'runnerName','syntheticTutorialsTest','visible',true);

assert(localErrorIs(@() ieRunTutorialExampleTests(config,'t_alpha'), ...
    'syntheticTutorialsTest:InvalidInput'));
assert(localErrorIs(@() ieRunTutorialExampleTests(config,'select','t_alpha'), ...
    'syntheticTutorialsTest:InvalidOption'));
assert(localErrorIs(@() ieRunTutorialExampleTests(config, ...
    'selection','t_alpha','start','t_alpha'), ...
    'syntheticTutorialsTest:InvalidInput'));
assert(localErrorIs(@() ieRunTutorialExampleTests(config,'mode','fast'), ...
    'syntheticTutorialsTest:InvalidMode'));
assert(localErrorIs(@() ieRunTutorialExampleTests(config,'visible','yes'), ...
    'syntheticTutorialsTest:InvalidVisible'));
assert(~isfolder(fullfile(repoRoot,'local')));

end

function testLegacyRNGDoesNotLeak(~)
%% Legacy random-number state from a script is cleared by the runner.

repoRoot = tempname;
tutorialDir = fullfile(repoRoot,'tutorials');
mkdir(tutorialDir);
cleanupObj = onCleanup(@() rmdir(repoRoot,'s'));
localWriteFile(fullfile(tutorialDir,'t_legacy_rng.m'), ...
    'randn(''seed'',0);');

config = struct('repositoryName','Synthetic', ...
    'repositoryRoot',repoRoot,'suiteKind','tutorials', ...
    'runnerName','syntheticTutorialsTest','visible',true);
runRecord = ieRunTutorialExampleTests(config);
assert(strcmp(runRecord.results.status,'Passed'));

rng('shuffle','twister');
rng('default');

end

function testLegacyRNGDoesNotBreakConditionalSkip(~)
%% Conditional skip hooks run after the runner restores modern RNG state.

repoRoot = tempname;
tutorialDir = fullfile(repoRoot,'tutorials');
mkdir(tutorialDir);
cleanupObj = onCleanup(@() rmdir(repoRoot,'s'));
localWriteFile(fullfile(tutorialDir,'t_pass.m'),'value = 1;');

localSetLegacyRandomState(repoRoot);
config = struct('repositoryName','Synthetic', ...
    'repositoryRoot',repoRoot,'suiteKind','tutorials', ...
    'runnerName','syntheticTutorialsTest','visible',true, ...
    'conditionalSkipFcn',@localRNGSensitiveSkipReason);
runRecord = ieRunTutorialExampleTests(config);
assert(strcmp(runRecord.results.status,'Passed'));

end

function reason = localRNGSensitiveSkipReason(~)
%% Exercise a skip hook that uses modern RNG while MATLAB may be in legacy mode.

rng('shuffle','twister');
reason = '';

end

function localSetLegacyRandomState(parentDir)
%% Enter MATLAB's legacy random-number mode for runner isolation testing.

legacySetupFile = fullfile(parentDir,'legacy_rng_setup.m');
localWriteFile(legacySetupFile,'randn(''seed'',0);');
run(legacySetupFile);

end

function status = localStatusOf(runRecord,stem)
%% Status of the result for one script stem, or empty if it was not run.

status = '';
for resultIndex = 1:numel(runRecord.results)
    [~,fileName] = fileparts(runRecord.results(resultIndex).file);
    if strcmp(fileName,stem)
        status = runRecord.results(resultIndex).status;
        return;
    end
end

end

function tf = localErrorIs(fcn,identifier)
%% True when calling fcn throws an error with this identifier.

tf = false;
try
    fcn();
catch exception
    tf = strcmp(exception.identifier,identifier);
end

end

function localWriteFile(fileName,fileText)
%% Write one synthetic script.

fid = fopen(fileName,'w');
assert(fid >= 0);
cleanupObj = onCleanup(@() fclose(fid));
fprintf(fid,'%s\n',fileText);

end
