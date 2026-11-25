function [stems,summary]=renderEngineEvolution(result,time,rpm,gear,options)
%RENDERENGINEEVOLUTION Continuous oscillators with RPM-conditioned amplitudes.
persistent lastTracks lastPath lastModel
options=engineSourceOptions(result,options);
path=struct;
for name={'referenceRPM','sourceRPMTime','sourceRPMValues','sourceGearTime','sourceGearValues','sourceAnchorRPM','sourceAnchorPosition'}
    if isfield(options,name{1}),path.(name{1})=options.(name{1});end
end
if isempty(lastModel) || ~isequaln(lastTracks,result.tracks) || ~isequaln(lastPath,path)
    lastModel=engineEvolutionModel(result,options);lastTracks=result.tracks;lastPath=path;
end
atlas=lastModel;
stems=zeros(numel(time),3);
summary=struct('used',~isempty(atlas.frequencies),'oscillatorCount',numel(atlas.frequencies), ...
    'method',atlas.method,'sourceTime',atlas.sourceTime,'sourcePitch',atlas.sourcePitch);
if ~summary.used,return;end
pitch=max(0,rpm/options.referenceRPM);cycles=cumtrapz(time,pitch);
unassignedPitch=pitch.^options.unassignedPitchSensitivity;
unassignedCycles=cumtrapz(time,unassignedPitch);
% Interpolate level controls at 10ms spacing; oscillator phase remains at the
% full audio rate and never resets at RPM-bin or gear boundaries.
control=unique([time(1);(time(1):.01:time(end))';time(end)]);
query=interp1(time,pitch,control,'linear');
query=max(atlas.pitch(1),min(atlas.pitch(end),query));
queryGear=interp1(time,gear,control,'previous');
names=["engine","whine","unassigned"];
for k=1:numel(atlas.frequencies)
    levels=zeros(size(control));
    [~,gearBin]=min(abs(queryGear-atlas.gears'),[],2);
    for g=1:numel(atlas.gears)
        selected=gearBin==g;
        if isscalar(atlas.pitch)
            levels(selected)=atlas.amplitudes(k,1,g);
        else
            levels(selected)=interp1(atlas.pitch,atlas.amplitudes(k,:,g)',query(selected),'linear');
        end
    end
    % Briefly blend timbre changes at a gear boundary, preserving phase.
    levels=movmean(levels,5);
    amplitude=interp1(control,levels,time,'linear');
    frequency=atlas.frequencies(k);
    group=find(names==atlas.groups(k),1);
    localPitch=pitch;localCycles=cycles;
    if group==3,localPitch=unassignedPitch;localCycles=unassignedCycles;end
    guard=min(1,max(0,(.49*result.Fs-frequency*localPitch)/(.04*result.Fs)));
    phase=2*pi*mod(k*.61803398875,1);
    stems(:,group)=stems(:,group)+amplitude.*guard.*cos(2*pi*frequency*localCycles+phase);
end
end
