function run = ieRunTutorialExampleTests(config,varargin)
% Run tutorial or example scripts using the shared validation engine.
%
% Syntax:
%   run = ieRunTutorialExampleTests(config)
%   run = ieRunTutorialExampleTests(config,'selection',scriptName)
%   run = ieRunTutorialExampleTests(config,'start',scriptName)
%   run = ieRunTutorialExampleTests(config,'mode','full')
%   run = ieRunTutorialExampleTests(config,'visible',true)
%
% Required config fields:
%   repositoryName, repositoryRoot, suiteKind, runnerName
%
% Optional config fields:
%   selector, start, mode, visible, skipPathPatterns, conditionalSkipFcn,
%   setupFcn
%
% Optional name-value pairs:
%   These are the public options of the repository wrappers, which pass
%   their arguments through. Each overrides the matching config field.
%   Errors in them carry the wrapper's name as the identifier prefix.
%
%   'selection' - Run only this script (config.selector).
%   'start'     - Run this script and every one after it (config.start).
%                 Not allowed together with 'selection'.
%   'mode'      - 'core' (default) or 'full' (config.mode). May be combined
%                 with 'selection' or 'start'.
%   'visible'   - Logical (config.visible). When false, no figure or app
%                 window appears, so a run does not take the keyboard
%                 focus. When true, the scripts run in this session and
%                 their figures appear as they would if run by hand. The
%                 default is true with 'selection', since someone checking
%                 one script expects to see its figures, and false
%                 otherwise. May be combined with any other option.
%
% Figure visibility:
%   With 'visible' false the scripts run in a second MATLAB process started
%   with -noFigureWindows. That process gets this session's path and
%   current folder, its output is shown here, and the run record is read
%   back from its checkpoint. Starting it adds some seconds to a run. The
%   scripts' variables are not in this session, so use 'visible',true to
%   debug a script. If this session was itself started with
%   -noFigureWindows, the scripts run here and no second process is used.
%
%   Hiding figures within the session does not work: the ISET app windows
%   and figure(h) set a figure's Visible property on, and a window made
%   visible that way stays on screen even if the property is set back off.
%
%   The config fields childProcess and runDirFile are set by the engine
%   for the second process and are not for callers.
%
% Skipping:
%   A script is skipped when its path matches a skip pattern, or when its
%   source has one of these comment markers:
%
%     % SkipFile        - Skipped in every mode.
%     % SkipUnlessFull  - Skipped in core mode, run in full mode. Also run
%                         when the script is named with 'selection'.
%
%   Path patterns take precedence over both markers and both modes.

config = localValidateConfig(config,varargin);
if ~isempty(config.setupFcn), config.setupFcn(); end

targetDir = fullfile(config.repositoryRoot,config.suiteKind);
if ~isfolder(targetDir)
    error('ieRunTutorialExampleTests:MissingTarget', ...
        'Suite directory does not exist: %s',targetDir);
end

allFiles = localDiscoverFiles(targetDir);
localRejectDuplicateStems(allFiles,targetDir);
selectedFiles = localSelectFiles(allFiles,targetDir,config.selector);
if isempty(selectedFiles) && ~isempty(config.selector)
    error('ieRunTutorialExampleTests:NoMatch', ...
        'No %s file matched "%s" in %s.', ...
        config.suiteKind,config.selector,targetDir);
end
selectedFiles = localStartFile(selectedFiles,targetDir,config.start);

% The selection errors above are raised in this session. Invisible runs
% then move to a MATLAB process that cannot show figure windows.
if ~config.visible && ~config.childProcess && localFigureWindowsShown
    run = localRunInChildProcess(config,numel(selectedFiles));
    return;
end

run = localCreateRun(config,targetDir,selectedFiles);
localWritePlannedFiles(run);
run = localRecordEvent(run,'RunStarted','');
if ~isempty(config.runDirFile)
    localWriteTextFile(config.runDirFile,run.runDir);
end

waitBarFlag = ieSessionGet('wait bar');
initClearFlag = ieSessionGet('init clear');
cleanupObj = onCleanup(@() localRestorePreferences(waitBarFlag,initClearFlag));
ieSessionSet('wait bar',false);
ieSessionSet('init clear',true);

fprintf('\n=========================================\n');
fprintf('Running %d scripts in %s\n',numel(selectedFiles),targetDir);
fprintf('Mode: %s\n',config.mode);
if ~config.visible, fprintf('Figures: not shown\n'); end
fprintf('Run log: %s\n',run.runDir);
fprintf('=========================================\n');

for fileIndex = 1:numel(selectedFiles)
    filePath = selectedFiles{fileIndex};
    [~,fileName,fileExt] = fileparts(filePath);
    run.currentIndex = fileIndex;
    run.currentFile = filePath;
    resultStartedAt = localTimestamp();
    run = localRecordEvent(run,'ScriptStarted', ...
        localEventDetail(fileIndex,numel(selectedFiles),filePath,''));
    fprintf('Run [%d/%d]: %s%s... ', ...
        fileIndex,numel(selectedFiles),fileName,fileExt);

    localResetRandomState;
    skipReason = localSkipReason(filePath,config);
    if ~isempty(skipReason)
        result = localMakeResult(filePath,'Skipped','', ...
            resultStartedAt,localTimestamp(),0);
        run.results(end+1) = result;
        fprintf('SKIPPED (%s)\n',skipReason);
        run = localRecordEvent(run,'ScriptSkipped', ...
            localEventDetail(fileIndex,numel(selectedFiles),filePath,skipReason));
        continue;
    end

    localResetISETState;
    timer = tic;
    [passed,errorText] = localExecuteFile(filePath,targetDir);
    durationSeconds = toc(timer);
    localResetISETState;

    if passed
        result = localMakeResult(filePath,'Passed','', ...
            resultStartedAt,localTimestamp(),durationSeconds);
        eventName = 'ScriptPassed';
        fprintf('\n-----OK-----\n');
    else
        result = localMakeResult(filePath,'Failed',errorText, ...
            resultStartedAt,localTimestamp(),durationSeconds);
        eventName = 'ScriptFailed';
        fprintf('\n----FAILED--\n');
        warning('Script failed: %s',errorText);
    end
    run.results(end+1) = result;
    run = localRecordEvent(run,eventName, ...
        localEventDetail(fileIndex,numel(selectedFiles),filePath,errorText));
end

run.state = 'Completed';
run.currentFile = '';
run.finishedAt = localTimestamp();
summaryText = sprintf('Passed=%d Failed=%d Skipped=%d', ...
    sum(strcmp({run.results.status},'Passed')), ...
    sum(strcmp({run.results.status},'Failed')), ...
    sum(strcmp({run.results.status},'Skipped')));
run = localRecordEvent(run,'RunCompleted',summaryText);
ieTestReport(run);

end

function config = localValidateConfig(config,options)
%% Validate and fill the shared runner configuration.

if ~isstruct(config) || ~isscalar(config)
    error('ieRunTutorialExampleTests:InvalidConfig', ...
        'config must be a scalar struct.');
end
requiredFields = {'repositoryName','repositoryRoot','suiteKind','runnerName'};
for fieldIndex = 1:numel(requiredFields)
    fieldName = requiredFields{fieldIndex};
    if ~isfield(config,fieldName) || isempty(config.(fieldName))
        error('ieRunTutorialExampleTests:MissingConfig', ...
            'Missing required config field: %s',fieldName);
    end
end

config.repositoryName = char(config.repositoryName);
config.repositoryRoot = char(config.repositoryRoot);
config.suiteKind = lower(char(config.suiteKind));
config.runnerName = char(config.runnerName);
if ~ismember(config.suiteKind,{'tutorials','examples'})
    error('ieRunTutorialExampleTests:InvalidSuiteKind', ...
        'suiteKind must be tutorials or examples.');
end

config = localApplyOptions(config,options);

if ~isfield(config,'selector'), config.selector = ''; end
if ~isfield(config,'start'), config.start = ''; end
if ~isfield(config,'mode') || isempty(config.mode), config.mode = 'core'; end
if ~isfield(config,'visible') || isempty(config.visible)
    % Someone checking one named script expects to see its figures.
    config.visible = ~isempty(config.selector);
end
if ~isfield(config,'skipPathPatterns'), config.skipPathPatterns = {}; end
if ~isfield(config,'conditionalSkipFcn'), config.conditionalSkipFcn = []; end
if ~isfield(config,'setupFcn'), config.setupFcn = []; end
config.selector = char(config.selector);
config.start = char(config.start);
if ~ischar(config.mode) && ~(isstring(config.mode) && isscalar(config.mode))
    error([config.runnerName ':InvalidMode'], ...
        'mode must be ''core'' or ''full''.');
end
config.mode = lower(char(config.mode));
if ~ismember(config.mode,{'core','full'})
    error([config.runnerName ':InvalidMode'], ...
        'Unknown mode "%s". Use ''core'' or ''full''.',config.mode);
end
if ~(islogical(config.visible) || isnumeric(config.visible)) || ...
        ~isscalar(config.visible)
    error([config.runnerName ':InvalidVisible'], ...
        'visible must be true or false.');
end
config.visible = logical(config.visible);
if ~isfield(config,'childProcess'), config.childProcess = false; end
if ~isfield(config,'runDirFile'), config.runDirFile = ''; end
if ischar(config.skipPathPatterns)
    config.skipPathPatterns = {config.skipPathPatterns};
end
if ~iscell(config.skipPathPatterns)
    error('ieRunTutorialExampleTests:InvalidSkipPatterns', ...
        'skipPathPatterns must be a cell array of character vectors.');
end
if ~isempty(config.conditionalSkipFcn) && ...
        ~isa(config.conditionalSkipFcn,'function_handle')
    error('ieRunTutorialExampleTests:InvalidConditionalSkipFcn', ...
        'conditionalSkipFcn must be a function handle.');
end
if ~isempty(config.setupFcn) && ~isa(config.setupFcn,'function_handle')
    error('ieRunTutorialExampleTests:InvalidSetupFcn', ...
        'setupFcn must be a function handle.');
end

end

function config = localApplyOptions(config,options)
%% Apply the wrappers' public name-value pairs to the configuration.

if isempty(options), return; end
usageText = ['Use name-value pairs: selection or start, ' ...
    'optionally with mode and visible.'];
if mod(numel(options),2) ~= 0
    error([config.runnerName ':InvalidInput'],usageText);
end

namesSeen = {};
for optionIndex = 1:2:numel(options)
    name = options{optionIndex};
    if ~ischar(name) && ~(isstring(name) && isscalar(name))
        error([config.runnerName ':InvalidInput'],usageText);
    end
    name = lower(char(name));
    switch name
        case 'selection'
            config.selector = options{optionIndex+1};
        case 'start'
            config.start = options{optionIndex+1};
        case 'mode'
            config.mode = options{optionIndex+1};
        case 'visible'
            config.visible = options{optionIndex+1};
        otherwise
            error([config.runnerName ':InvalidOption'], ...
                'Unknown option "%s". Use selection, start, mode, or visible.', ...
                name);
    end
    namesSeen{end+1} = name; %#ok<AGROW>
end
if all(ismember({'selection','start'},namesSeen))
    error([config.runnerName ':InvalidInput'], ...
        'Use selection or start, not both.');
end

end

function files = localDiscoverFiles(targetDir)
%% Discover canonical plain-text tutorial/example sources.

entries = [dir(fullfile(targetDir,'**','t_*.m')); ...
    dir(fullfile(targetDir,'**','s_*.m'))];
files = cell(numel(entries),1);
for fileIndex = 1:numel(entries)
    files{fileIndex} = fullfile(entries(fileIndex).folder,entries(fileIndex).name);
end
files = files(~cellfun(@localIsUnderDevelopment,files));
files = unique(files);
files = sort(files);

end

function tf = localIsUnderDevelopment(filePath)
%% True when a script lives below an underDevelopment directory.

parts = strsplit(localNormalizePath(filePath),filesep);
tf = any(strcmpi(parts,'underDevelopment'));

end

function localRejectDuplicateStems(files,targetDir)
%% Reject ambiguous duplicate script stems before execution.

stems = cell(size(files));
for fileIndex = 1:numel(files)
    [~,stems{fileIndex}] = fileparts(files{fileIndex});
end
[uniqueStems,~,groupIndex] = unique(stems);
counts = accumarray(groupIndex,1);
duplicates = uniqueStems(counts > 1);
if isempty(duplicates), return; end

details = cell(size(duplicates));
for duplicateIndex = 1:numel(duplicates)
    matches = files(strcmp(stems,duplicates{duplicateIndex}));
    matches = cellfun(@(x) localRelativePath(x,targetDir),matches, ...
        'UniformOutput',false);
    details{duplicateIndex} = sprintf('%s: %s',duplicates{duplicateIndex}, ...
        strjoin(matches,', '));
end
error('ieRunTutorialExampleTests:DuplicateStem', ...
    'Duplicate script stems are not supported. %s',strjoin(details,' | '));

end

function selectedFiles = localSelectFiles(files,targetDir,selector)
%% Select all files or one file by stem, name, relative path, or full path.

if isempty(selector)
    selectedFiles = files;
    return;
end
selector = localNormalizePath(selector);
targetDir = localNormalizePath(targetDir);
if startsWith(selector,['.' filesep]), selector = selector(3:end); end
if startsWith(selector,[targetDir filesep])
    selector = extractAfter(selector,strlength(targetDir)+1);
end

matches = false(size(files));
for fileIndex = 1:numel(files)
    filePath = localNormalizePath(files{fileIndex});
    [~,fileName,fileExt] = fileparts(filePath);
    relativePath = localRelativePath(filePath,targetDir);
    matches(fileIndex) = strcmp(fileName,selector) || ...
        strcmp([fileName fileExt],selector) || ...
        strcmp(relativePath,selector) || strcmp(filePath,selector);
end
selectedFiles = files(matches);

end

function selectedFiles = localStartFile(files,targetDir,start)
%% Trim the execution plan so it begins with the requested file.

if isempty(start)
    selectedFiles = files;
    return;
end
matches = localSelectFiles(files,targetDir,start);
if isempty(matches)
    error('ieRunTutorialExampleTests:NoStartMatch', ...
        'No selected file matched start "%s" in %s.',start,targetDir);
end
startIndex = find(strcmp(files,matches{1}),1);
selectedFiles = files(startIndex:end);

end

function run = localCreateRun(config,targetDir,plannedFiles)
%% Construct the canonical run record and output paths.

timeStamp = char(datetime('now','Format','yyyy-MM-dd_HHmmss'));
localDir = fullfile(config.repositoryRoot,'local');
if ~isfolder(localDir), mkdir(localDir); end
runDir = fullfile(localDir,sprintf('%s_%s',timeStamp,config.runnerName));
suffix = 1;
while isfolder(runDir)
    runDir = fullfile(localDir,sprintf('%s_%s_%d', ...
        timeStamp,config.runnerName,suffix));
    suffix = suffix+1;
end
mkdir(runDir);

run = struct();
run.schemaVersion = 1;
run.repositoryName = config.repositoryName;
run.repositoryRoot = config.repositoryRoot;
run.suiteKind = config.suiteKind;
run.runnerName = config.runnerName;
run.targetDir = targetDir;
run.selector = config.selector;
run.start = config.start;
run.mode = config.mode;
run.visible = config.visible;
run.state = 'Running';
run.startedAt = localTimestamp();
run.lastEventAt = run.startedAt;
run.finishedAt = '';
run.plannedFiles = plannedFiles;
run.currentIndex = 0;
run.currentFile = '';
run.results = localEmptyResults();
run.runDir = runDir;
run.checkpointFile = fullfile(runDir,'checkpoint.mat');
run.progressFile = fullfile(runDir,'progress.log');

end

function results = localEmptyResults
%% Empty canonical per-file result array.

results = struct('file',{},'status',{},'error',{}, ...
    'startedAt',{},'finishedAt',{},'durationSeconds',{});

end

function result = localMakeResult(file,status,errorText,startedAt,finishedAt,durationSeconds)
%% Construct one canonical file result.

result = struct('file',file,'status',status,'error',errorText, ...
    'startedAt',startedAt,'finishedAt',finishedAt, ...
    'durationSeconds',durationSeconds);

end

function localWritePlannedFiles(run)
%% Persist the deterministic execution plan for convenient inspection.

fid = fopen(fullfile(run.runDir,'planned-files.txt'),'w');
if fid < 0, return; end
cleanupObj = onCleanup(@() fclose(fid));
for fileIndex = 1:numel(run.plannedFiles)
    fprintf(fid,'%s\n',run.plannedFiles{fileIndex});
end

end

function run = localRecordEvent(run,eventName,detail)
%% Append a progress event and atomically checkpoint the canonical run.

run.lastEventAt = localTimestamp();
line = sprintf('[%s] %s',run.lastEventAt,eventName);
if ~isempty(detail), line = sprintf('%s | %s',line,detail); end

fid = fopen(run.progressFile,'a');
if fid >= 0
    fprintf(fid,'%s\n',line);
    fclose(fid);
end
localSaveCheckpoint(run);

end

function localSaveCheckpoint(run)
%% Atomically replace checkpoint.mat with the latest run record.

temporaryFile = [tempname(run.runDir) '.mat'];
cleanupObj = onCleanup(@() localDeleteIfPresent(temporaryFile));
save(temporaryFile,'run');
[moved,message] = movefile(temporaryFile,run.checkpointFile,'f');
if ~moved
    error('ieRunTutorialExampleTests:CheckpointWriteFailed', ...
        'Could not update checkpoint: %s',message);
end

end

function localDeleteIfPresent(fileName)
%% Delete a temporary checkpoint if an update fails.

if isfile(fileName), delete(fileName); end

end

function reason = localSkipReason(filePath,config)
%% Return an empty string or the reason this file is skipped.

commonPatterns = {'deprecated','development','Development', ...
    'xNotOnPath','library'};
patterns = [commonPatterns config.skipPathPatterns];
reason = '';
for patternIndex = 1:numel(patterns)
    if contains(filePath,patterns{patternIndex})
        reason = sprintf('path pattern: %s',patterns{patternIndex});
        return;
    end
end

fileText = fileread(filePath);
if localHasSourceMarker(fileText,'SkipFile')
    reason = 'source marker: % SkipFile';
    return;
elseif localHasSourceMarker(fileText,'UTTBSkip')
    reason = 'legacy source marker: % UTTBSkip';
    return;
elseif localHasSourceMarker(fileText,'SkipUnlessFull') && ...
        strcmp(config.mode,'core') && isempty(config.selector)
    % Naming a script with 'selection' is a request to run it, so it
    % overrides this marker. It does not override % SkipFile.
    reason = 'source marker: % SkipUnlessFull (core mode)';
    return;
end

if isempty(config.conditionalSkipFcn), return; end
conditionalResult = config.conditionalSkipFcn(filePath);
if islogical(conditionalResult) && conditionalResult
    reason = 'conditional skip';
elseif ischar(conditionalResult) || ...
        (isstring(conditionalResult) && isscalar(conditionalResult))
    reason = char(conditionalResult);
end

end

function tf = localHasSourceMarker(fileText,marker)
%% Match a distinct comment marker with optional horizontal whitespace.

pattern = sprintf('(?m)^[ \\t]*%%[ \\t]*%s(?:[ \\t\\r]|$)', ...
    regexptranslate('escape',marker));
tf = ~isempty(regexp(fileText,pattern,'once'));

end

function localResetISETState
%% Reset figures, variables, and vcSESSION using the supported initializer.

localResetRandomState;
ieSessionSet('wait bar',false);
ieSessionSet('init clear',true);
ieInit;
drawnow;

end

function localResetRandomState
%% Restore MATLAB's modern random-number generator after legacy scripts.

rng('default');

end

function [passed,errorText] = localExecuteFile(filePath,targetDir)
%% Run one script from its directory in this isolated function workspace.

currentDir = pwd;
cleanupObj = onCleanup(@() cd(currentDir));
if ~localIsWithin(filePath,targetDir)
    error('ieRunTutorialExampleTests:OutsideTarget', ...
        'Script path is outside target directory: %s',filePath);
end
cd(fileparts(filePath));
try
    % fprintf('Running %s\n',filePath);
    run(filePath);
    passed = true;
    errorText = '';
catch exception
    passed = false;
    errorText = localCompactError(getReport(exception,'extended','hyperlinks','off'));
end

end

function tf = localIsWithin(filePath,targetDir)
%% Test path containment at a directory boundary.

filePath = localNormalizePath(filePath);
targetDir = localNormalizePath(targetDir);
tf = strcmp(filePath,targetDir) || startsWith(filePath,[targetDir filesep]);

end

function localRestorePreferences(waitBarFlag,initClearFlag)
%% Restore preferences changed by the engine after a normal MATLAB return.

ieSessionSet('wait bar',waitBarFlag);
ieSessionSet('init clear',initClearFlag);

end

function tf = localFigureWindowsShown
%% True unless this MATLAB session was started with figure windows disabled.

try
    tf = matlab.ui.internal.isFigureShowEnabled;
catch
    % The internal query is missing in this release. Assume windows show.
    tf = true;
end

end

function run = localRunInChildProcess(config,nFiles)
%% Run the suite in a second MATLAB process that shows no figure windows.

jobDir = tempname;
mkdir(jobDir);
cleanupObj = onCleanup(@() rmdir(jobDir,'s'));
jobFile = fullfile(jobDir,'job.mat');
config.childProcess = true;
config.runDirFile = fullfile(jobDir,'runDir.txt');
matlabPath = path;
workingDir = pwd;
save(jobFile,'config','matlabPath','workingDir');

% The path is restored before config is loaded, so that function handles
% in config resolve. A startup file may have changed the path by then.
statement = sprintf(['job = load(''%s'',''matlabPath'',''workingDir''); ' ...
    'path(job.matlabPath); cd(job.workingDir); ' ...
    'job = load(''%s'',''config''); ' ...
    'ieRunTutorialExampleTests(job.config);'],jobFile,jobFile);
matlabExe = fullfile(matlabroot,'bin','matlab');
command = sprintf('"%s" -noFigureWindows -batch "%s"',matlabExe,statement);

fprintf('\nRunning %d scripts in a second MATLAB process, ',nFiles);
fprintf('so that no figure windows appear.\n');
fprintf('Use ''visible'',true to run them in this session.\n');
status = system(command);

if ~isfile(config.runDirFile)
    error('ieRunTutorialExampleTests:ChildProcessFailed', ...
        ['The second MATLAB process stopped before the run started ' ...
        '(exit status %d). Its output is above.'],status);
end
runDir = strtrim(fileread(config.runDirFile));
checkpoint = load(fullfile(runDir,'checkpoint.mat'),'run');
run = checkpoint.run;
if ~strcmp(run.state,'Completed')
    warning('ieRunTutorialExampleTests:ChildProcessIncomplete', ...
        ['The second MATLAB process stopped before the run completed ' ...
        '(exit status %d). Last active file: %s'],status,run.currentFile);
end

end

function localWriteTextFile(fileName,fileText)
%% Write one line of text to a file.

fid = fopen(fileName,'w');
if fid < 0
    error('ieRunTutorialExampleTests:FileOpenFailed', ...
        'Could not write %s',fileName);
end
cleanupObj = onCleanup(@() fclose(fid));
fprintf(fid,'%s\n',fileText);

end

function value = localTimestamp
%% Stable human-readable timestamp.

value = char(datetime('now','Format','yyyy-MM-dd HH:mm:ss'));

end

function detail = localEventDetail(fileIndex,totalFiles,filePath,message)
%% Format one progress-log detail string.

detail = sprintf('[%d/%d] %s',fileIndex,totalFiles,filePath);
if ~isempty(message), detail = sprintf('%s | %s',detail,message); end

end

function value = localCompactError(value)
%% Collapse a multiline MATLAB report for logs and summaries.

value = strtrim(value);
value = regexprep(value,'\s*\n\s*',' | ');

end

function pathName = localRelativePath(filePath,targetDir)
%% Return a normalized path relative to targetDir.

filePath = localNormalizePath(filePath);
targetDir = localNormalizePath(targetDir);
prefix = [targetDir filesep];
if startsWith(filePath,prefix)
    pathName = char(extractAfter(filePath,strlength(prefix)));
else
    pathName = filePath;
end

end

function pathName = localNormalizePath(pathName)
%% Normalize separators without requiring the path to exist.

pathName = char(pathName);
pathName = strrep(pathName,'/',filesep);
pathName = strrep(pathName,'\',filesep);

end
