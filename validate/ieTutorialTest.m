function run = ieTutorialTest(varargin)
% Run ISETCam tutorials through the shared tutorial/example test engine.
%
% Syntax:
%   run = ieTutorialTest
%   run = ieTutorialTest('selection',scriptName)
%   run = ieTutorialTest('start',scriptName)
%   run = ieTutorialTest('mode','full')
%   run = ieTutorialTest('mode','full','start',scriptName)
%
% With no arguments, all tutorials run in core mode. 'selection' runs only
% scriptName; 'start' runs scriptName and every tutorial after it.
%
% 'mode' is 'core' (default) or 'full', and may be combined with
% 'selection' or 'start'. A script whose source has the comment marker
% '% SkipUnlessFull' is skipped in core mode and run in full mode. It is
% also run when named with 'selection'. A script marked '% SkipFile', or
% under an excluded directory, is skipped in every mode.
%
% The options are parsed by ieRunTutorialExampleTests.

config = struct();
config.repositoryName = 'ISETCam';
config.repositoryRoot = isetRootPath;
config.suiteKind = 'tutorials';
config.runnerName = mfilename;
config.skipPathPatterns = { ...
    [filesep 'data' filesep], ...
    ['hyperspectral' filesep 'support']};
config.conditionalSkipFcn = @localConditionalSkip;

run = ieRunTutorialExampleTests(config,varargin{:});

end

function reason = localConditionalSkip(filePath)
%% Skip preference-sensitive GUI tutorials in restricted sessions.

reason = '';
[~,fileName] = fileparts(filePath);
if ~strcmp(fileName,'t_guiISETPref'), return; end
if ~usejava('desktop') || localCannotLoadPrefs()
    reason = 'preference-sensitive GUI tutorial in a restricted session';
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
