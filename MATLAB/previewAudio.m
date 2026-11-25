function [preview,metadata] = previewAudio(result,playback,volume)
%PREVIEWAUDIO Compare the selected excerpts without an added ending.
% Buffers are preserved apart from their shared playback gain.
% Optional metadata identifies segment boundaries in compare mode.
validateattributes(volume,{'numeric'},{'scalar','>=',0,'<=',1});
fs = result.Fs;
metadata = struct('segments',struct([]),'syntheticTailSeconds',0, ...
    'crossfadeSeconds',0,'playbackGain',0,'Fs',fs);
switch string(playback)
    case "compare"
        kinds = ["reference","reconstruction"];
    case {"reference","reconstruction","steady","sweep"}
        kinds = string(playback);
    case "none"
        preview = [];
        return
    otherwise
        error("Unknown playback mode.");
end
preview = zeros(0,1);
for k = 1:numel(kinds)
    kind = kinds(k);
    segment = result.(kind)(:);
    boundary = struct('kind',kind,'originalStartSample',1, ...
        'originalEndSample',numel(segment),'transitionStartSample',numel(segment)+1, ...
        'shutdownEndSample',numel(segment),'stoppedSample',numel(segment)+1);
    offset = numel(preview);
    boundary.originalStartSample = offset+1;
    boundary.originalEndSample = boundary.originalEndSample+offset;
    boundary.transitionStartSample = boundary.transitionStartSample+offset;
    boundary.shutdownEndSample = boundary.shutdownEndSample+offset;
    boundary.stoppedSample = boundary.stoppedSample+offset;
    if k==1
        metadata.segments = boundary;
    else
        metadata.segments(k) = boundary;
    end
    preview = [preview;segment]; %#ok<AGROW>
    if k<numel(kinds)
        preview = [preview;zeros(round(.3*fs),1)]; %#ok<AGROW>
    end
end
if ~isempty(preview)
    sharedPeak = max(abs([result.reference(:);result.reconstruction(:);preview]));
    metadata.playbackGain = volume/max(sharedPeak,eps);
    preview = metadata.playbackGain*preview;
end
end
