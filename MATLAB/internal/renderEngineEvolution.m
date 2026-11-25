function [stems,summary]=renderEngineEvolution(result,time,rpm,gear,options)
%RENDERENGINEEVOLUTION Continuous oscillators with RPM-conditioned amplitudes.
persistent lastTracks lastPath lastModel lastPhaseIndex
options=engineSourceOptions(result,options);
path=struct;
for name={'referenceRPM','sourceRPMTime','sourceRPMValues','sourceGearTime','sourceGearValues','sourceAnchorRPM','sourceAnchorPosition','whineOrderMode'}
    if isfield(options,name{1}),path.(name{1})=options.(name{1});end
end
if isfield(result,'candidateGuides'),path.candidateGuides=result.candidateGuides;end
if isempty(lastModel) || ~isequaln(lastTracks,result.tracks) || ~isequaln(lastPath,path)
    lastModel=engineEvolutionModel(result,options);lastTracks=result.tracks;lastPath=path;
    lastPhaseIndex=(1:numel(lastModel.frequencies))';
    if lastModel.whineOrders.stableTracks>0
        baselineOptions=options;baselineOptions.whineOrderMode=0;
        baseline=engineEvolutionModel(result,baselineOptions);
        for group=["engine","unassigned"]
            current=find(lastModel.groups==group);
            original=find(baseline.groups==group);
            [matched,index]=ismember(lastModel.frequencies(current),baseline.frequencies(original));
            lastPhaseIndex(current(matched))=original(index(matched));
        end
    end
end
atlas=lastModel;
stems=zeros(numel(time),3);
summary=struct('used',~isempty(atlas.frequencies),'oscillatorCount',numel(atlas.frequencies), ...
    'method',atlas.method,'sourceTime',atlas.sourceTime,'sourcePitch',atlas.sourcePitch, ...
    'whineOrders',atlas.whineOrders);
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
[~,gearBin]=min(abs(queryGear-atlas.gears'),[],2);
for k=1:numel(atlas.frequencies)
    levels=zeros(size(control));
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
    phase=2*pi*mod(lastPhaseIndex(k)*.61803398875,1);
    stems(:,group)=stems(:,group)+amplitude.*guard.*cos(2*pi*frequency*localCycles+phase);
end
end
