function ieViewer(rgb)
%Calls imageViewer depending on version number
%
% To deprecate
%
%   ieViewer(rgb)
%
% We handle the case of more than 3 sensors prior to getting here.
% This routine only exists for some backward compatibility with Matlab.
%
% The Image Viewer app is not a figure, so MATLAB's -noFigureWindows
% startup option does not stop it from appearing. When MATLAB was started
% with that option, as the tutorial and example test runners do, this
% function returns without opening the viewer.
%
% See also
%   imageViewer, ieRunTutorialExampleTests

try
    if ~matlab.ui.internal.isFigureShowEnabled, return; end
catch
    % The internal query is missing in this release. Show the viewer.
end

matlabV = version;

if str2num(matlabV(1)) > 6 %#ok<ST2NM>
    % The viewer appears to want images scaled between 0 and 1.
    % So I rescale.
    if ismatrix(rgb), rgb = rgb/max(rgb(:)); end
    imageViewer(rgb);
else
    imageViewer(rgb);
end

end
