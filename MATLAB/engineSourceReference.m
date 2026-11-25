function reference=engineSourceReference(path,bounds)
%ENGINESOURCEREFERENCE User-supplied RPM anchors, separate from classification.
% These entries calibrate only the supplied project recordings. Names never
% determine engine/whine assignments. Startup and edited pull RPMs are proxies.
settings=engineRPMDefaults;
reference=struct('known',false,'referenceRPM',NaN,'anchorPosition',"middle", ...
    'sourceRPMTime',[],'sourceRPMValues',[],'sourceGearTime',[],'sourceGearValues',[], ...
    'note',"Uncalibrated source. Set Source RPM anchor manually; the default is not a measurement.");
projectRoot=fileparts(fileparts(mfilename('fullpath')));
path=replace(lower(string(path)),"\","/");
isFile=@(name)strcmp(path,replace(lower(string(fullfile(projectRoot,name))),"\","/"));
duration=diff(bounds);
if isFile('idle.mp3')
    reference.known=true;reference.referenceRPM=settings.cammedIdleRPM;
    reference.sourceRPMTime=[0;duration];
    reference.sourceRPMValues=settings.cammedIdleRPM*[1;1];
    reference.note="User reference: established cammed idle near 800 RPM; highest-confidence anchor, still not telemetry.";
elseif isFile('RTidle.wav')
    if bounds(2)>=settings.rtSettledAfterSeconds
        reference.known=true;reference.referenceRPM=settings.rtSettledStartupRPM;
        reference.anchorPosition="end";
        reference.note="R/T startup, not warm 800-RPM idle. Anchor the selected settled tail near 1500 RPM; earlier pitch is tracked relatively. Approximate anchor, not telemetry.";
    else
        reference.note="R/T startup: selection ends before the assumed settled region. Select a later tail to anchor near 1500 RPM, or set a manual RPM anchor.";
    end
elseif isFile(fullfile('MATLAB','sounds.mp3')) && bounds(2)<=settings.firstPullDuration+.002
    profile=simulateEngine('Challenger reference',struct('duration',settings.firstPullDuration, ...
        'initialRPM',settings.firstPullInitialRPM,'initialGear',1,'presetRelease',false, ...
        'referenceShiftTimes',settings.firstPullShiftTimes));
    clock=unique([bounds(1);profile.time(profile.time>bounds(1) & profile.time<bounds(2));bounds(2)]);
    reference.known=true;
    reference.sourceRPMTime=clock-bounds(1);
    reference.sourceRPMValues=interp1(profile.time,profile.rpm,clock,'linear');
    reference.sourceGearTime=reference.sourceRPMTime;
    reference.sourceGearValues=interp1(profile.time,profile.gear,clock,'previous');
    reference.referenceRPM=interp1(clock,reference.sourceRPMValues,mean(bounds));
    reference.note="First pull: starts near 1500 RPM in first gear; four estimated shifts, last partly cut off. Uses an illustrative RPM trajectory, not measured telemetry.";
elseif isFile(fullfile('MATLAB','sounds.mp3')) && bounds(1)>=settings.firstPullDuration-.002
    reference.note="Low-priority second clip: reported 60 to 80–90 mph after steady highway cruising, no audible shifts within the edit. A high cruising gear is plausible, but a pre-clip downshift is unknown. No automatic RPM/gear is assigned; use the road-speed hypotheses only as context.";
elseif isFile(fullfile('MATLAB','sounds.mp3'))
    reference.note="Selection crosses the two sounds.mp3 recordings. Select one clip before calibrating RPM; the cut is not an engine-speed change.";
end
end
