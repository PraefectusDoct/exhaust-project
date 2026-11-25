function path=engineRecordingPath(recording)
%ENGINERECORDINGPATH Resolve data-file provenance without relying on WHICH.
% Audio outside the MATLAB search path can be readable but invisible to WHICH.
located=char(recording);
if ~isfile(located),located=which(located);end
if isempty(located) || ~isfile(located)
    error('EngineAudio:RecordingNotFound','Recording not found: %s',string(recording));
end
listing=dir(located);
path=string(fullfile(listing.folder,listing.name));
end
