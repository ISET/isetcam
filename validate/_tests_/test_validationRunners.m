function tests = test_validationRunners()
tests = functiontests(localfunctions);
end

function testPublicRunnerLocations(testCase)
%% Public validation entry points live together in validate.

validateDir = fileparts(fileparts(mfilename('fullpath')));
runnerNames = {'ieUnitTest','ieTutorialTest','ieSampleTest', ...
    'ieRunTutorialSampleTests','ieTestReport'};
for runnerIndex = 1:numel(runnerNames)
    runnerPath = which(runnerNames{runnerIndex});
    verifyEqual(testCase,fileparts(runnerPath),validateDir);
end

end

function testTutorialOptionNames(testCase)
%% Removed option aliases fail before a tutorial run begins.

verifyError(testCase,@() ieTutorialTest('select','t_missing'), ...
    'ieTutorialTest:InvalidOption');
verifyError(testCase,@() ieTutorialTest('t_missing'), ...
    'ieTutorialTest:InvalidInput');
verifyError(testCase,@() ieTutorialTest('mode','fast'), ...
    'ieTutorialTest:InvalidMode');
verifyError(testCase,@() ieTutorialTest('selection','t_missing','start','t_missing'), ...
    'ieTutorialTest:InvalidInput');

end

function testSampleOptionNames(testCase)
%% Removed option aliases fail before a sample run begins.

verifyError(testCase,@() ieSampleTest('select','s_missing'), ...
    'ieSampleTest:InvalidOption');
verifyError(testCase,@() ieSampleTest('s_missing'), ...
    'ieSampleTest:InvalidInput');
verifyError(testCase,@() ieSampleTest('mode','fast'), ...
    'ieSampleTest:InvalidMode');
verifyError(testCase,@() ieSampleTest('selection','s_missing','start','s_missing'), ...
    'ieSampleTest:InvalidInput');

end
