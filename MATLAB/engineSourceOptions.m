function options=engineSourceOptions(result,options)
%ENGINESOURCEOPTIONS Resolve one consistent RPM anchor for every renderer.
settings=engineRPMDefaults;
if ~isfield(options,'referenceRPM'),options.referenceRPM=settings.manualReferenceRPM;end
if ~isfield(options,'useSourceCalibration'),options.useSourceCalibration=true;end
% Caller-supplied trajectories take precedence, including first-clip fits.
if isfield(options,'sourceRPMTime') && isfield(options,'sourceRPMValues'),return;end
if ~options.useSourceCalibration,return;end
if ~isfield(result,'sourceReference') && isfield(result,'sourcePath') && isfield(result,'sourceBounds')
    result.sourceReference=engineSourceReference(result.sourcePath,result.sourceBounds);
end
if ~isfield(result,'sourceReference'),return;end
reference=result.sourceReference;
if reference.known && ~isempty(reference.sourceRPMTime)
    options.sourceRPMTime=reference.sourceRPMTime;options.sourceRPMValues=reference.sourceRPMValues;
    if ~isempty(reference.sourceGearTime)
        options.sourceGearTime=reference.sourceGearTime;options.sourceGearValues=reference.sourceGearValues;
    end
elseif reference.known
    options.sourceAnchorRPM=reference.referenceRPM;
    options.sourceAnchorPosition=reference.anchorPosition;
end
end
