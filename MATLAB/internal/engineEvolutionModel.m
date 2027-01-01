function model=engineEvolutionModel(result,options)
%ENGINEEVOLUTIONMODEL Fit an RPM-conditioned oscillator atlas from all windows.
% Uses fitted parameters, never stored recording samples. Source RPM is an
% estimate: explicit reference trajectories take precedence over spectral shift.
model=struct('frequencies',[],'groups',strings(0,1),'pitch',[], ...
    'amplitudes',[],'gears',1,'sourceTime',[],'sourcePitch',[],'method',"Unavailable", ...
    'whineOrders',struct('stableTracks',0,'recoveredTracks',0,'referenceHz',[]));
options=engineSourceOptions(result,options);
if ~isfield(result,'tracks') || isempty(result.tracks),return;end
tracks=result.tracks;
valid=isfinite(tracks.Hz)&tracks.Hz>15&isfinite(tracks.Amplitude)&tracks.Amplitude>0;
tracks=tracks(valid,:);
if isempty(tracks),return;end
time=unique(tracks.Time);
if numel(time)<2,return;end
if isfield(options,'sourceRPMTime') && isfield(options,'sourceRPMValues') && ...
        numel(options.sourceRPMTime)>1
    validateattributes(options.sourceRPMTime,{'numeric'},{'vector','finite','increasing'});
    validateattributes(options.sourceRPMValues,{'numeric'},{'vector','finite','positive'});
    if numel(options.sourceRPMTime)~=numel(options.sourceRPMValues)
        error('Source RPM times and values must have equal lengths.');
    end
    pitch=interp1(options.sourceRPMTime,options.sourceRPMValues,time,'linear','extrap')/options.referenceRPM;
    method="Estimated reference RPM trajectory";
else
    settings=engineRPMDefaults;
    motion=tracks.Hz<=settings.engineMotionCeilingHz;
    motionTime=unique(tracks.Time(motion));
    if sum(motion)>=12 && numel(motionTime)>=3
        relative=estimatePitch(tracks(motion,:),motionTime);
        query=max(motionTime(1),min(motionTime(end),time));
        pitch=interp1(motionTime,relative,query,'linear');
        method="Low-band spectral motion; RPM is not measured";
    else
        pitch=estimatePitch(tracks,time);
        method="Spectral-shift fallback; RPM is not measured";
    end
    if isfield(options,'sourceAnchorRPM')
        anchor=max(1,round(numel(time)/2));
        if string(options.sourceAnchorPosition)=="end",anchor=numel(time);end
        pitch=pitch/pitch(anchor)*options.sourceAnchorRPM/options.referenceRPM;
        method="Relative tone motion with user-supplied settled-RPM anchor";
    end
end
pitch=max(eps,pitch);
rowPitch=interp1(time,pitch,tracks.Time,'linear');
frequency=tracks.Hz./rowPitch;
measured=frequency;
groups=repmat("unassigned",height(tracks),1);
if ismember('CandidateGroup',tracks.Properties.VariableNames)
    groups=string(tracks.CandidateGroup);
else
    groups(tracks.Hz<=1500)="engine";groups(tracks.Hz>=2000)="whine";
end
names=["engine","whine","unassigned"];
if isfield(options,'whineOrderMode') && options.whineOrderMode>0 && ...
        isfield(options,'sourceRPMTime') && numel(options.sourceRPMTime)>1 && ...
        isfield(result,'candidateGuides') && ismember('CandidateGroup',tracks.Properties.VariableNames)
    [frequency,groups,model.whineOrders]=engineWhineOrders( ...
        tracks,rowPitch,groups,result.candidateGuides,options.whineOrderMode);
end
[~,group]=ismember(groups,names);group(group==0)=3;
% Fine order bins coalesce successive fitted observations without retaining
% one oscillator for every time window. Weighted centers retain sub-bin detail.
bin=round(144*log2(max(15,frequency)/15));
[keys,~,row]=unique([bin group],'rows');
power=tracks.Amplitude.^2;
centers=accumarray(row,frequency.*power)./max(accumarray(row,power),eps);
if max(pitch)-min(pitch)<.03
    anchors=mean(pitch);
else
    anchors=linspace(min(pitch),max(pitch),min(16,max(4,round(numel(time)/8))));
end
% Each band has its own observation grid; divide by its frame count, rather
% than counting only windows in which a particular oscillator happened to fit.
band=ones(height(tracks),1);
if isfield(result,'optionsUsed') && isfield(result.optionsUsed,'BandSplitHz')
    band=1+double(tracks.Hz>result.optionsUsed.BandSplitHz);
end
[frameKeys,~,frame]=unique([tracks.Time band],'rows');
framePitch=interp1(time,pitch,frameKeys(:,1),'linear');
if isscalar(anchors)
    rpmBin=ones(size(framePitch));
else
    rpmBin=round(1+(framePitch-anchors(1))/(anchors(end)-anchors(1))*(numel(anchors)-1));
end
rpmBin=max(1,min(numel(anchors),rpmBin));
frameGear=ones(size(framePitch));
if isfield(options,'sourceGearTime') && isfield(options,'sourceGearValues')
    frameGear=interp1(options.sourceGearTime,options.sourceGearValues,frameKeys(:,1),'previous','extrap');
end
gears=unique(frameGear);profiles=zeros(size(keys,1),numel(anchors),numel(gears));
for g=1:numel(gears)
    for b=1:max(band)
        frameSelected=frameGear==gears(g)&frameKeys(:,2)==b;
        observations=accumarray(rpmBin(frameSelected),1,[numel(anchors) 1]);
        keep=band==b & frameSelected(frame);
        values=accumarray([row(keep) rpmBin(frame(keep))],power(keep), ...
            [size(keys,1) numel(anchors)])./max(observations',1);
        observed=observations>0;
        if sum(observed)>1
            query=max(min(anchors(observed)),min(max(anchors(observed)),anchors));
            values=interp1(anchors(observed),values(:,observed)',query(:),'linear')';
        elseif any(observed)
            values=repmat(values(:,observed),1,numel(anchors));
        end
        profiles(:,:,g)=profiles(:,:,g)+values;
    end
end
profiles=sqrt(max(0,profiles));
energy=mean(mean(profiles.^2,3),2);
keep=false(size(energy));budgets=[128 192 192];
for g=1:3
    ids=find(keys(:,2)==g);[~,rank]=sort(energy(ids),'descend');
    ids=ids(rank(1:min(budgets(g),numel(rank))));keep(ids)=true;
end
% Each whine order gets a bounded local tuning slope. Sparse observations
% keep the original constant order. Use unsnapped data even after grouping.
mass=accumarray(row,power);
meanPitch=accumarray(row,rowPitch.*power)./max(mass,eps);
dx=rowPitch-meanPitch(row);
deviation=max(-.006,min(.006,measured./max(centers(row),eps)-1));
slope=accumarray(row,power.*dx.*deviation)./max(accumarray(row,power.*dx.^2)+.002*mass,eps);
slope(accumarray(row,1)<5 | keys(:,2)~=2)=0;
model.tuningSlope=max(-.012,min(.012,slope(keep)));
model.centerPitch=meanPitch(keep);
% Only use repeatable spectral peaks across several RPM bins as a gentle
% fixed-frequency resonance. A moving order alone is insufficient.
model.resonanceHz=[];
whine=groups=="whine";
if nnz(whine)>=30 && numel(anchors)>=4
    bins=round(24*log2(max(tracks.Hz(whine),100)/100))+1;
    speedBin=1+floor(3.99*(rowPitch(whine)-min(pitch))/(max(pitch)-min(pitch)));
    histogram=accumarray([bins speedBin],power(whine),[max(bins) 4]);
    relative=histogram./max(max(histogram,[],1),eps);
    support=sum(relative>.035,2);
    evidence=sum(sqrt(relative),2).*(support>=3);
    [strength,rank]=maxk(evidence,min(3,numel(evidence)));
    model.resonanceHz=100*2.^((rank(strength>0)-1)/24);
end
model.frequencies=centers(keep);
model.groups=names(keys(keep,2))';
model.pitch=anchors(:);
model.amplitudes=profiles(keep,:,:);model.gears=gears;
model.sourceTime=time;model.sourcePitch=pitch;model.method=method;
end

function pitch=estimatePitch(tracks,time)
% Compare log-frequency peak maps to the middle of the clip. A continuity
% penalty reduces harmonic/octave swaps without forbidding a gear-change dip.
grid=(log2(30):1/48:log2(20000))';
[~,frame]=min(abs(tracks.Time-time'),[],2);
bin=max(1,min(numel(grid),round(1+(log2(tracks.Hz)-grid(1))*48)));
map=accumarray([bin frame],tracks.Amplitude.^.7,[numel(grid) numel(time)]);
map=conv2(map,[.2;.6;.2],'same');
middle=max(1,round(numel(time)/2));
template=mean(map(:,max(1,middle-2):min(numel(time),middle+2)),2);
shifts=-64:64;cost=zeros(numel(shifts),numel(time));
for k=1:numel(shifts)
    shifted=interp1((1:numel(grid))',template,(1:numel(grid))'-shifts(k),'linear',0);
    cost(k,:)=1-(shifted'*map)./max(norm(shifted)*sqrt(sum(map.^2,1)),eps);
end
distance=abs(shifts'-shifts);
penalty=.12*min(distance/5,2);
path=zeros(size(cost));running=cost(:,1)+.025*abs(shifts')/48;
for k=2:numel(time)
    [previous,index]=min(running+penalty,[],1);
    running=cost(:,k)+previous';path(:,k)=index';
end
[~,state]=min(running);sequence=zeros(numel(time),1);
for k=numel(time):-1:1
    sequence(k)=shifts(state);
    if k>1,state=path(state,k);end
end
sequence=movmedian(sequence,3);
pitch=2.^((sequence-sequence(middle))/48);
end
