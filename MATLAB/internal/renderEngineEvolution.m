function [stems,summary]=renderEngineEvolution(result,time,rpm,gear,options)
%RENDERENGINEEVOLUTION Continuous oscillators with RPM-conditioned amplitudes.
persistent lastTracks lastPath lastModel lastPhaseIndex renderKey cachedStems
options=engineSourceOptions(result,options);
path=struct;
for name={'referenceRPM','sourceRPMTime','sourceRPMValues','sourceGearTime','sourceGearValues','sourceAnchorRPM','sourceAnchorPosition','whineOrderMode'}
    if isfield(options,name{1}),path.(name{1})=options.(name{1});end
end
if isfield(result,'candidateGuides'),path.candidateGuides=result.candidateGuides;end
if isfield(result,'optionsUsed') && isfield(result.optionsUsed,'BandSplitHz')
    path.splitHz=result.optionsUsed.BandSplitHz;
end
if isempty(lastModel) || ~isequaln(lastTracks,result.tracks) || ~isequaln(lastPath,path)
    renderKey=[];cachedStems=[];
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
summary=struct('used',~isempty(atlas.frequencies),'oscillatorCount',numel(atlas.frequencies), ...
    'method',atlas.method,'sourceTime',atlas.sourceTime,'sourcePitch',atlas.sourcePitch, ...
    'whineOrders',atlas.whineOrders);
if ~summary.used,stems=zeros(numel(time),3);return;end
summary.resonanceHz=atlas.resonanceHz;
% Reuse only raw oscillators. Mix, shift envelope, gain, EQ, noise, and
% startup always run again. Keep at most one bounded entry per worker.
key=struct('time',time,'rpm',rpm,'gear',gear,'fs',result.Fs);
for field={'dynamicWhine','mechanicalDetail','unassignedPitchSensitivity','blowerLoad','blowerTime'}
    if isfield(options,field{1}),key.(field{1})=options.(field{1});end
end
summary.reused=false;
if ~isempty(renderKey) && isequaln(renderKey,key)
    stems=cachedStems;summary.reused=true;return
end
stems=zeros(numel(time),3);
pitch=max(0,rpm/options.referenceRPM);cycles=cumtrapz(time,pitch);
unassignedPitch=pitch.^options.unassignedPitchSensitivity;
unassignedCycles=cumtrapz(time,unassignedPitch);
% Interpolate level controls at 10ms spacing; oscillator phase remains at the
% full audio rate and never resets at RPM-bin or gear boundaries.
control=unique([time(1);(time(1):.01:time(end))';time(end)]);
controlPitch=interp1(time,pitch,control,'linear');
query=max(atlas.pitch(1),min(atlas.pitch(end),controlPitch));
queryGear=interp1(time,gear,control,'previous');
names=["engine","whine","unassigned"];
[~,gearBin]=min(abs(queryGear-atlas.gears'),[],2);
detail=isfield(options,'mechanicalDetail') && options.mechanicalDetail && ...
    isfield(options,'dynamicWhine') && options.dynamicWhine;
if detail
    % A small crank-synchronous speed ripple with zero mean over a turn.
    crank=2*pi*cycles*options.referenceRPM/60;
    ripple=(.00035*sin(crank)+.00010*sin(2*crank))*60/(2*pi*options.referenceRPM);
    variation=1+.018*sin(2*crank)+.009*sin(4*crank);
end
% Interpolate all oscillator levels per gear at once at control rate.
profile=zeros(numel(control),numel(atlas.frequencies));
for g=1:numel(atlas.gears)
    selected=gearBin==g;
    if ~any(selected),continue;end
    if isscalar(atlas.pitch)
        profile(selected,:)=repmat(atlas.amplitudes(:,1,g)',nnz(selected),1);
    else
        profile(selected,:)=interp1(atlas.pitch,atlas.amplitudes(:,:,g)',query(selected),'linear');
    end
end
profile=movmean(profile,5,1);
for k=1:numel(atlas.frequencies)
    levels=profile(:,k);
    if ~any(levels),continue;end
    amplitude=interp1(control,levels,time,'linear');
    frequency=atlas.frequencies(k);
    group=find(names==atlas.groups(k),1);
    localPitch=pitch;localCycles=cycles;
    if group==3,localPitch=unassignedPitch;localCycles=unassignedCycles;end
    if group==2 && isfield(options,'dynamicWhine') && options.dynamicWhine
        % The recorded amplitude profile is per order and gear. Higher
        % orders also respond more strongly to changes in blower load.
        order=60*frequency/options.referenceRPM;
        sensitivity=order/(order+45);
        if isfield(options,'blowerLoad')
            gain=1+(.14+.36*sensitivity)*(options.blowerLoad-1);
            amplitude=amplitude.*interp1(options.blowerTime,gain,time,'linear');
        end
        if atlas.tuningSlope(k)~=0
            tuning=atlas.tuningSlope(k)*(query-atlas.centerPitch(k));
            tuning=interp1(control,max(-.004,min(.004,tuning)),time,'linear');
            localPitch=pitch.*(1+tuning);
            localCycles=cumtrapz(time,localPitch);
        end
    end
    if detail && group==2
        localCycles=localCycles+ripple;
        amplitude=amplitude.*variation;
        if ~isempty(atlas.resonanceHz)
            hz=frequency*controlPitch;
            distance=min(abs(log2(max(hz,1)./atlas.resonanceHz(:)')),[],2);
            response=1+.095*exp(-.5*(distance/.09).^2);
            amplitude=amplitude.*interp1(control,response,time,'linear');
        end
    end
    guard=min(1,max(0,(.49*result.Fs-frequency*localPitch)/(.04*result.Fs)));
    phase=2*pi*mod(lastPhaseIndex(k)*.61803398875,1);
    stems(:,group)=stems(:,group)+amplitude.*guard.*cos(2*pi*frequency*localCycles+phase);
end
if numel(time)<=3000000
    renderKey=key;cachedStems=stems;
else
    renderKey=[];cachedStems=[];
end
end
