function [result,section] = runEnginePreview(recording,sectionSeconds,maxTones,peakFloorDb,bandHz,curve,frameMs,options)
% Compute the same in-memory preview for the script and the comparison window.
    if nargin < 8, options = struct; end
    section = spectrogramAnalyzer(recording,-80,sectionSeconds(1),sectionSeconds(2),[],[],[],false);
    result = reconstructTones(section,maxTones,peakFloorDb,bandHz,curve,frameMs,options);
    result = candidateComponents(result);
    result.bandMetrics = reconstructionMetrics(result);
    result.sourcePath = engineRecordingPath(recording);
    result.sourceBounds = [section.time(1),section.time(end)+1/section.Fs];
    result.sourceReference=engineSourceReference(result.sourcePath,result.sourceBounds);
end
