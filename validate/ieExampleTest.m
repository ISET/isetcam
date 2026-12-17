function run = ieExampleTest(varargin)
% Run ISETCam examples through the shared tutorial/example test engine.
%
% Syntax:
%   run = ieExampleTest
%   run = ieExampleTest('selection',scriptName)
%   run = ieExampleTest('start',scriptName)
%   run = ieExampleTest('mode','full')
%   run = ieExampleTest('mode','full','start',scriptName)
%   run = ieExampleTest('visible',true)
%
% With no arguments, all examples run in core mode. 'selection' runs only
% scriptName; 'start' runs scriptName and every example after it.
%
% 'mode' is 'core' (default) or 'full', and may be combined with
% 'selection' or 'start'. A script whose source has the comment marker
% '% SkipUnlessFull' is skipped in core mode and run in full mode. It is
% also run when named with 'selection'. A script marked '% SkipFile', or
% under an excluded directory, is skipped in every mode.
%
% 'visible' is true or false, and may be combined with any other option.
% When false, the scripts run in a second MATLAB process started with
% -noFigureWindows, so no figure or app window appears and the run does
% not take the keyboard focus. Its output is shown here and the run record
% is returned as usual. When true, the scripts run in this session and
% their figures appear. The default is true with 'selection', so that
% checking one script shows its figures, and false otherwise.
%
% The options are parsed by ieRunTutorialExampleTests.

config = struct();
config.repositoryName = 'ISETCam';
config.repositoryRoot = isetRootPath;
config.suiteKind = 'examples';
config.runnerName = mfilename;
config.skipPathPatterns = { ...
    [filesep 'data' filesep], ...
    ['scripts' filesep 'image' filesep 'jpegFiles'], ...
    ['scripts' filesep 'optics' filesep 'chromAb']};
config.conditionalSkipFcn = @localConditionalSkip;

run = ieRunTutorialExampleTests(config,varargin{:});

end

function reason = localConditionalSkip(filePath)
%% Skip preference-sensitive GUI examples in restricted sessions.

reason = '';
[~,fileName] = fileparts(filePath);
if ~strcmp(fileName,'s_initFont'), return; end
if ~usejava('desktop') || localCannotLoadPrefs()
    reason = 'preference-sensitive GUI example in a restricted session';
end

end

function tf = localCannotLoadPrefs
%% Detect environments where MATLAB preferences cannot be read safely.

tf = false;
try
    getpref('ISET','waitbar',true);
catch
    tf = true;
end

end
