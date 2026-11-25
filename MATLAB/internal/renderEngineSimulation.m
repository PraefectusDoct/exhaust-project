function [audio,fs,diagnostics] = renderEngineSimulation(result,simulation,options)
%RENDERENGINESIMULATION Render candidate stems and reconstructed auxiliary sounds.
% The third output maps a possible startup prefix to the simulation clock.
% All candidate renders use the same full-mix normalization, preserving sums.
if nargin<3, options=struct; end
options=engineSourceOptions(result,options);
rpmDefaults=engineRPMDefaults;
defaults=struct('referenceRPM',rpmDefaults.manualReferenceRPM,'noiseLevel',1,'component',"all", ...
    'engineStrength',1,'whineStrength',1,'rpmSensitivity',1, ...
    'engineRPMExponent',.2,'whineRPMExponent',-.5,'idleStrength',.6, ...
    'transientWhineStrength',.35,'spectralEvolution',1,'whineAttack',.10,'whineRelease',.30, ...
    'whineOrderMode',0,'whinePedalExponent',.7,'whineShiftDepth',1,'whineReferenceGain',1, ...
    'idleFadeInSeconds',7,'idleReleaseSeconds',.04, ...
    'idleAttackSeconds',.12,'idleFullRPM',800,'idleCeilingRPM',1500, ...
    'idleFadeCurvature',2, ...
    'downshiftWhineStrength',.5,'includeUnassigned',true, ...
    'textureEvolution',true,'unassignedStrength',1,'unassignedPitchSensitivity',1, ...
    'unassignedRPMExponent',0);
fields=fieldnames(defaults);
for k=1:numel(fields)
    if ~isfield(options,fields{k}), options.(fields{k})=defaults.(fields{k}); end
end
component=lower(string(options.component));
if ~any(component==["all","engine","whine","unassigned"])
    error('Unknown candidate component.');
end
validateattributes(options.referenceRPM,{'numeric'},{'scalar','real','finite','positive'});
for name=["noiseLevel","engineStrength","whineStrength","rpmSensitivity","idleStrength","transientWhineStrength"]
    validateattributes(options.(name),{'numeric'},{'scalar','real','finite','nonnegative'});
end
validateattributes(options.spectralEvolution,{'numeric','logical'},{'scalar','real','finite','>=',0,'<=',1});
validateattributes(options.whineAttack,{'numeric'},{'scalar','real','finite','positive'});
validateattributes(options.whineRelease,{'numeric'},{'scalar','real','finite','positive'});
validateattributes(options.whineOrderMode,{'numeric'},{'scalar','integer','>=',0,'<=',2});
validateattributes(options.whinePedalExponent,{'numeric'},{'scalar','real','finite','positive'});
validateattributes(options.whineShiftDepth,{'numeric'},{'scalar','real','finite','>=',0,'<=',1});
validateattributes(options.whineReferenceGain,{'numeric'},{'scalar','real','finite','nonnegative'});
validateattributes(options.downshiftWhineStrength,{'numeric'},{'scalar','real','finite','>=',0,'<=',2});
validateattributes(options.includeUnassigned,{'logical','numeric'},{'scalar','binary'});
validateattributes(options.textureEvolution,{'logical','numeric'},{'scalar','binary'});
validateattributes(options.unassignedStrength,{'numeric'},{'scalar','real','finite','>=',0,'<=',4});
validateattributes(options.unassignedPitchSensitivity,{'numeric'},{'scalar','real','finite','>=',0,'<=',1.5});
validateattributes(options.unassignedRPMExponent,{'numeric'},{'scalar','real','finite','>=',-1,'<=',1});
validateattributes(options.idleFadeInSeconds,{'numeric'},{'scalar','real','finite','positive'});
validateattributes(options.idleAttackSeconds,{'numeric'},{'scalar','real','finite','positive'});
validateattributes(options.idleFullRPM,{'numeric'},{'scalar','real','finite','positive'});
validateattributes(options.idleCeilingRPM,{'numeric'},{'scalar','real','finite','>',options.idleFullRPM});
validateattributes(options.idleFadeCurvature,{'numeric'},{'scalar','real','finite','>=',0,'<=',8});
validateattributes(options.idleReleaseSeconds,{'numeric'},{'scalar','real','finite','positive'});
validateattributes(options.engineRPMExponent,{'numeric'},{'scalar','real','finite'});
validateattributes(options.whineRPMExponent,{'numeric'},{'scalar','real','finite'});
fs=result.Fs;
tones=result.tones;
if isfield(result,'model') && isfield(result.model,'tones'), tones=result.model.tones; end
if isfield(result,'model') && isfield(result.model,'toneGroups') && ...
        numel(result.model.toneGroups)==height(tones)
    groups=string(result.model.toneGroups);
else
    groups=repmat("unassigned",height(tones),1);
    groups(tones.Hz<=1500)="engine"; groups(tones.Hz>=2000)="whine";
end
names=["engine","whine","unassigned"];
t=(0:round(simulation.time(end)*fs)-1)'/fs;
diagnostics=struct('startupSampleCount',0,'startupDuration',0, ...
    'timelineOffsetSeconds',0,'startupTime',zeros(0,1),'startupRPM',zeros(0,1), ...
    'startupSourceDuration',0,'startupHandoffDuration',0, ...
    'startupIdleOnsetSeconds',0,'startupIdleFadeSeconds',0, ...
    'normalizationGain',1,'Fs',fs,'includeUnassigned',logical(options.includeUnassigned), ...
    'downshiftWhineStrength',options.downshiftWhineStrength, ...
    'downshiftWhineEnvelope',zeros(0,1),'downshiftWhineGain',zeros(0,1), ...
    'downshiftWhineEventTimes',zeros(0,1));
if isempty(t), audio=zeros(0,1); return; end
rpm=interp1(simulation.time,simulation.rpm,t,'linear');
gear=ones(size(t));
if isfield(simulation,'gear'),gear=interp1(simulation.time,simulation.gear,t,'previous');end
shiftGain=interp1(simulation.time,simulation.shiftGain,t,'linear');
idleRPM=800; ceilingRPM=6500;
if isfield(simulation,'options')
    if isfield(simulation.options,'idleRPM'), idleRPM=simulation.options.idleRPM; end
    if isfield(simulation.options,'maxRPM'), ceilingRPM=simulation.options.maxRPM; end
end
fraction=min(1,max(0,rpm/max(idleRPM,eps)));
running=fraction.^2.*(3-2*fraction);
pitch=max(0,rpm/options.referenceRPM);
cycles=cumtrapz(t,pitch);
unassignedPitch=pitch.^options.unassignedPitchSensitivity;
unassignedCycles=cumtrapz(t,unassignedPitch);
% Smooth load separately for the engine orders and the high whine candidate.
% RPM compensation emphasizes engine growth and softens the high band's level
% as it shifts upward; this is an editable timbre map, not source calibration.
controlTime=unique([(0:.01:simulation.time(end))';simulation.time(end)]);
controlRPM=interp1(simulation.time,simulation.rpm,controlTime,'linear');
controlPedal=interp1(simulation.time,simulation.throttle,controlTime,'linear');
speed=min(1,max(0,(controlRPM-idleRPM)/max(1,ceilingRPM-idleRPM)));
coast=.22+.36*sqrt(speed);
engineTarget=coast+(1-coast).*controlPedal;
whineTarget=(.16+.84*controlPedal.^options.whinePedalExponent).*(.35+.65*sqrt(speed));
engineLevel=smoothControl(controlTime,engineTarget,.06,.25);
pedalRate=[0;max(0,diff(controlPedal)./diff(controlTime))];
transient=smoothControl(controlTime,min(1,pedalRate/4),.03,.25);
whineTarget=whineTarget.*(1+options.transientWhineStrength*transient);
whineLevel=smoothControl(controlTime,whineTarget,options.whineAttack,options.whineRelease);
ratio=max(.25,controlRPM/options.referenceRPM);
engineLevel=options.engineStrength*engineLevel.* ...
    ratio.^(options.engineRPMExponent*options.rpmSensitivity);
whineLevel=options.whineStrength*whineLevel.* ...
    ratio.^(options.whineRPMExponent*options.rpmSensitivity);
if options.whineReferenceGain~=1
    % The fitted level comes from a hard pull. Blend it out at low pedal.
    loadWeight=min(1,controlPedal/.6);
    whineLevel=whineLevel.*(1+(options.whineReferenceGain-1)*loadWeight.^2);
end
[downshiftEnvelope,downshiftTimes]=downshiftAccent(controlTime,simulation);
downshiftGain=1+options.downshiftWhineStrength*downshiftEnvelope;
whineLevel=whineLevel.*downshiftGain;
engineGain=interp1(controlTime,engineLevel,t,'linear').*shiftGain.*running;
whineShiftGain=shiftGain;
if options.whineShiftDepth~=1
    whineShiftGain=1-options.whineShiftDepth*(1-shiftGain);
end
whineGain=interp1(controlTime,whineLevel,t,'linear').*whineShiftGain.*running;
unassignedTarget=(.30+.70*controlPedal.^.65).*ratio.^options.unassignedRPMExponent;
unassignedLevel=options.unassignedStrength*smoothControl(controlTime,unassignedTarget,.10,.35);
textureGain=interp1(controlTime,unassignedLevel,t,'linear').*shiftGain.*running;
evolutionSummary=struct('used',false,'oscillatorCount',0,'method',"Central-window model", ...
    'sourceTime',[],'sourcePitch',[], ...
    'whineOrders',struct('stableTracks',0,'recoveredTracks',0,'referenceHz',[]));
if options.spectralEvolution>0 && isfield(result,'tracks') && ~isempty(result.tracks)
    [evolving,evolutionSummary]=renderEngineEvolution(result,t,rpm,gear,options);
end
% A fully evolving render does not contribute central-window tones.
if evolutionSummary.used && options.spectralEvolution==1
    stems=evolving;
else
    stems=zeros(numel(t),3);
    toneRPM=repmat(options.referenceRPM,height(tones),1);
    if isfield(options,'sourceRPMValues') || isfield(options,'sourceAnchorRPM')
        sourceTimes=[];sourceSpeeds=[];
        if isfield(options,'sourceRPMTime')
            sourceTimes=options.sourceRPMTime;sourceSpeeds=options.sourceRPMValues;
        elseif isfield(result,'tracks') && ~isempty(result.tracks)
            sourceAtlas=engineEvolutionModel(result,options);
            sourceTimes=sourceAtlas.sourceTime;sourceSpeeds=sourceAtlas.sourcePitch*options.referenceRPM;
        end
        if numel(sourceTimes)>1
            toneTimes=repmat(mean([sourceTimes(1) sourceTimes(end)]),height(tones),1);
            if isfield(result,'model') && isfield(result.model,'toneSourceTimes') && ...
                    numel(result.model.toneSourceTimes)==height(tones)
                toneTimes=result.model.toneSourceTimes;
            end
            toneTimes=max(sourceTimes(1),min(sourceTimes(end),toneTimes));
            toneRPM=interp1(sourceTimes,sourceSpeeds,toneTimes,'linear');
        end
    end
    for k=1:height(tones)
        group=find(names==groups(k),1);
        if isempty(group), group=3; end
        frequency=tones.Hz(k)*options.referenceRPM/toneRPM(k);
        localPitch=pitch;localCycles=cycles;
        if group==3,localPitch=unassignedPitch;localCycles=unassignedCycles;end
        guard=min(1,max(0,(.49*fs-frequency*localPitch)/(.04*fs)));
        stems(:,group)=stems(:,group)+tones.Amplitude(k)*guard.* ...
            cos(2*pi*frequency*localCycles+tones.PhaseRad(k));
    end
    if evolutionSummary.used
        stems=(1-options.spectralEvolution)*stems+options.spectralEvolution*evolving;
    end
end
stems(:,1)=stems(:,1).*engineGain;
stems(:,2)=stems(:,2).*whineGain;
stems(:,3)=stems(:,3).*textureGain;
textureSummary=struct('used',false,'method',"Static residual spectrum",'rpmAnchors',[]);
if options.noiseLevel>0 && isfield(result,'model') && ...
        isfield(result.model,'noisePSD') && ~isempty(result.model.noisePSD)
    if options.textureEvolution
        source=evolutionSummary;
        if isempty(source.sourceTime) && isfield(result,'tracks') && ~isempty(result.tracks)
            source=engineEvolutionModel(result,options);
        end
        [texture,whineTexture,textureSummary]=renderEngineTexture(result,t,rpm,options,source);
    end
    if ~textureSummary.used,[texture,whineTexture]=modelTexture(result.model,fs,numel(t));end
    stems(:,2)=stems(:,2)+options.noiseLevel*whineGain.*whineTexture;
    stems(:,3)=stems(:,3)+options.noiseLevel*textureGain.*texture;
end
if isfield(options,'whineEqualizer')
    b=options.whineEqualizer(:);
    validateattributes(b,{'numeric'},{'real','finite','nonempty'});
    if mod(numel(b),2)~=1,error('The whine equalizer needs an odd number of taps.');end
    delay=(numel(b)-1)/2;
    equalized=fftfilt(b,[stems(:,2);zeros(delay,1)]);
    stems(:,2)=equalized(delay+(1:numel(t)));
end
auxiliary=struct;
if isfield(options,'auxiliarySounds'), auxiliary=options.auxiliarySounds;
elseif isfield(options,'auxiliary'), auxiliary=options.auxiliary;
elseif isfield(result,'auxiliary'), auxiliary=result.auxiliary;
end
idleBlend=zeros(size(t));
idleBoost=ones(size(t));
startup=zeros(0,1);
startupTailRMS=0;
desiredIdleRMS=0;
if isfield(auxiliary,'startup') && ~isempty(auxiliary.startup.audio)
    startup=atSampleRate(auxiliary.startup,fs)*options.engineStrength;
    settledCount=min(numel(startup),round(.75*fs));
    startupTailRMS=sqrt(mean(startup(end-settledCount+1:end).^2));
end
% Reserve the startup prefix before constructing idle, so its loop phase can
% continue across the prefix/drive boundary without restarting the waveform.
withStartup=simulation.throttle(1)==0 && ~isempty(startup);
overlap=0; prefixCount=0; idleOnset=0; preIdleCount=0;
if withStartup
    % A small pedal step is not a flooring event. Weight causal pedal/RPM
    % rates by load, and exclude gear transitions from the RPM derivative.
    controlGear=ones(size(controlTime));
    if isfield(simulation,'gear')
        controlGear=interp1(simulation.time,simulation.gear,controlTime,'previous');
    end
    rpmRate=[0;max(0,diff(controlRPM)./diff(controlTime))];
    controlShift=interp1(simulation.time,simulation.shiftGain,controlTime,'linear');
    rpmRate(controlShift<.999 | [false;diff(controlGear)~=0])=0;
    urgency=smoothStep((controlPedal-.25)/.5).* ...
        smoothStep(max(pedalRate/4,rpmRate/1200));
    departure=find(controlPedal>.02 | controlRPM>idleRPM+100,1);
    handoff=.75;
    if ~isempty(departure) && controlTime(departure)<=1.5
        handoff=1.5-(1.5-.08)*urgency(departure);
    end
    overlap=min([round(handoff*fs),numel(startup)-1,numel(t)]);
    if handoff<=.081
        % Preserve the existing sharp flooring handoff.
        startupCross=.5-.5*cos(pi*linspace(0,1,overlap)');
    else
        localDuration=handoff-(handoff-.08)*smoothControl(controlTime,urgency,.03,.15);
        phase=cumtrapz(t(1:overlap), ...
            1./interp1(controlTime,localDuration,t(1:overlap),'linear'));
        phase=min(1,phase/max((overlap-1)/fs/handoff,eps));
        startupCross=smoothStep(phase);
    end
    prefixCount=numel(startup)-overlap;
    idleOnset=min(round(.8*fs),prefixCount);
    preIdleCount=prefixCount-idleOnset;
end
prefixIdle=zeros(prefixCount,1);
prefixIdleBlend=zeros(prefixCount,1);
idleContribution=zeros(size(t));
if isfield(auxiliary,'idle') && ~isempty(auxiliary.idle.audio)
    clip=steadyIdleLoop(atSampleRate(auxiliary.idle,fs),fs);
    % Chop is an independent RPM layer: steady load/gear do not turn it off.
    % Only a genuinely rapid, loaded acceleration adds temporary suppression.
    lowRPMBlend=smoothStep((controlRPM-max(0,idleRPM-180))/180);
    % A tunable exponential taper reduces the separate chop recording as
    % RPM rises. This is a mix approximation, not a measured engine law.
    % Subtract its endpoint so it reaches zero continuously at the ceiling.
    position=min(1,max(0,(controlRPM-options.idleFullRPM)/ ...
        (options.idleCeilingRPM-options.idleFullRPM)));
    curvature=options.idleFadeCurvature;
    if curvature<=eps
        upper=1-position;
    else
        upper=(exp(-curvature*position)-exp(-curvature))/(-expm1(-curvature));
    end
    rpmWeight=lowRPMBlend.*upper;
    rpmRise=[0;max(0,diff(controlRPM)./diff(controlTime))];
    controlShift=interp1(simulation.time,simulation.shiftGain,controlTime,'linear');
    controlGear=ones(size(controlTime));
    if isfield(simulation,'gear')
        controlGear=interp1(simulation.time,simulation.gear,controlTime,'previous');
    end
    rpmRise(controlShift<.999 | [false;diff(controlGear)~=0])=0;
    rapid=smoothStep((controlPedal-.35)/.45).* ...
        smoothStep(max(pedalRate/4,rpmRise/1200));
    suppression=smoothControl(controlTime,rapid,.025,.25);
    targetControl=rpmWeight.*(1-.9*suppression);
    envelope=smoothControl(controlTime,targetControl,options.idleAttackSeconds,options.idleReleaseSeconds);
    % The seven-second entry applies only to ignition, never to a later
    % steady RPM or gentle pedal change. It shares the prefix's fade clock.
    if withStartup
        envelope=envelope.*smoothStep((controlTime+preIdleCount/fs)/options.idleFadeInSeconds);
    end
    idleBlend=interp1(controlTime,envelope,t,'linear');
    idleBlend=min(1,max(0,idleBlend)).*double(rpm>0);
    engineRMS=sqrt(sum(tones.Amplitude(groups=="engine").^2)/2);
    if engineRMS<eps && isfield(result,'model') && isfield(result.model,'referenceRMS')
        engineRMS=.75*result.model.referenceRMS;
    end
    idleExtended=repeatReconstruction(clip,numel(t)+preIdleCount,fs);
    idle=idleExtended(preIdleCount+1:end);
    % The idle recording has its own constant level, independent of the
    % throttle/RPM gain map. Only the eligibility envelope fades it away.
    % The default .6 balance leaves room for the ordinary engine underneath.
    desiredIdleRMS=.85*startupTailRMS;
    if startupTailRMS<=eps
        desiredIdleRMS=engineRMS*options.engineStrength*.22* ...
            (idleRPM/options.referenceRPM)^(options.engineRPMExponent*options.rpmSensitivity);
    end
    idleBoost=desiredIdleRMS./max(engineRMS*engineGain,eps);
    if preIdleCount>0
        prefixAge=(0:preIdleCount-1)'/fs;
        prefixIdleBlend(idleOnset+1:end)=smoothStep(prefixAge/options.idleFadeInSeconds)*rpmWeight(1);
        prefixIdle(idleOnset+1:end)=idleExtended(1:preIdleCount).* ...
            prefixIdleBlend(idleOnset+1:end)*desiredIdleRMS*options.idleStrength;
    end
    % Fade only the independent cam layer; ordinary engine orders continue.
    idleContribution=idleBlend.*idle*desiredIdleRMS*options.idleStrength;
    stems(:,1)=stems(:,1)+idleContribution;
end
stems(rpm<=0,:)=0;
fadeCount=min(round(.01*fs),floor(numel(t)/2));
ramp=linspace(0,1,fadeCount)';
if ~withStartup, stems(1:fadeCount,:)=stems(1:fadeCount,:).*ramp; end
stems(end-fadeCount+1:end,:)=stems(end-fadeCount+1:end,:).*flipud(ramp);
idleContribution(end-fadeCount+1:end)=idleContribution(end-fadeCount+1:end).*flipud(ramp);
% Startup is controlled by the FIRST throttle point, including custom curves.
% Other candidate stems receive an equally long silent prefix for alignment.
if withStartup
    startupRamp=min(round(.01*fs),numel(startup));
    startup(1:startupRamp)=startup(1:startupRamp).*linspace(0,1,startupRamp)';
    prefix=zeros(prefixCount,3);
    if any(prefixIdle)
        % Cam entry uses one seven-second clock across startup and driving.
        % Retire startup separately into the remaining running-engine share;
        % the cam layer never jumps to full level at the prefix boundary.
        prefix(:,1)=startup(1:prefixCount).*(1-prefixIdleBlend)+prefixIdle;
        cross=startupCross;
        ordinaryEngine=stems(1:overlap,1)-idleContribution(1:overlap);
        stems(1:overlap,2:3)=stems(1:overlap,2:3).*sqrt(cross);
        stems(1:overlap,1)=sqrt(cross).*ordinaryEngine+ ...
            idleContribution(1:overlap)+sqrt(1-cross).* ...
            (1-idleBlend(1:overlap)).*startup(prefixCount+1:end);
        diagnostics.startupIdleOnsetSeconds=idleOnset/fs;
        diagnostics.startupIdleFadeSeconds=options.idleFadeInSeconds;
    else
        % Blend the ordinary engine for a gentle launch; do not introduce
        % an ineligible cam layer under sustained pedal or elevated RPM.
        cross=startupCross;
        prefix(:,1)=startup(1:prefixCount);
        stems(1:overlap,:)=stems(1:overlap,:).*sqrt(cross);
        stems(1:overlap,1)=stems(1:overlap,1)+ ...
            startup(prefixCount+1:end).*sqrt(1-cross);
    end
    stems=[prefix;stems];
    diagnostics.startupSampleCount=prefixCount;
    diagnostics.startupDuration=prefixCount/fs;
    diagnostics.timelineOffsetSeconds=prefixCount/fs;
    diagnostics.startupSourceDuration=numel(startup)/fs;
    diagnostics.startupHandoffDuration=overlap/fs;
    diagnostics.startupTime=linspace(0,prefixCount/fs,120)';
    u=diagnostics.startupTime/max(prefixCount/fs,eps);
    % An illustrative gauge trajectory, not RPM extracted from the recording.
    diagnostics.startupRPM=interp1([0 .08 .18 .40 1],[0 180 1500 idleRPM simulation.rpm(1)],u,'pchip');
end
included=[true true logical(options.includeUnassigned)];
fullMix=sum(stems(:,included),2);
% Keep common headroom for every solo, including an excluded unassigned solo.
% The same includeUnassigned choice gives every stem the same normalization.
normalization=1/max([1;abs(fullMix);abs(stems(:))]);
diagnostics.normalizationGain=normalization;
if component=="all", audio=fullMix*normalization;
else, audio=stems(:,names==component)*normalization;
end
diagnostics.evolution=evolutionSummary;
diagnostics.textureEvolution=textureSummary;
diagnostics.unassignedLevel=unassignedLevel;
diagnostics.transientWhineEnvelope=transient;
diagnostics.downshiftWhineEnvelope=downshiftEnvelope;
diagnostics.downshiftWhineGain=downshiftGain;
diagnostics.downshiftWhineEventTimes=downshiftTimes;
diagnostics.controlTime=controlTime;
diagnostics.engineLevel=engineLevel;
diagnostics.whineLevel=whineLevel;
diagnostics.driveTime=t;
diagnostics.idleBlend=idleBlend;
diagnostics.prefixIdleBlend=prefixIdleBlend;
diagnostics.idleFadeInSeconds=options.idleFadeInSeconds;
diagnostics.idleControlMode="Independent RPM layer";
diagnostics.idleFullRPM=options.idleFullRPM;
diagnostics.idleCeilingRPM=options.idleCeilingRPM;
diagnostics.idleFadeCurvature=options.idleFadeCurvature;
diagnostics.idleReleaseSeconds=options.idleReleaseSeconds;
diagnostics.idleGain=idleBlend*desiredIdleRMS*options.idleStrength;
diagnostics.idleBoost=idleBoost;
diagnostics.startupTailRMS=startupTailRMS;
diagnostics.idleTargetRMS=desiredIdleRMS;
diagnostics.engineRPMExponent=options.engineRPMExponent;
diagnostics.whineRPMExponent=options.whineRPMExponent;
diagnostics.note="Editable timbre mapping; auxiliary vehicle labels and startup gauge RPM are illustrative.";
end

function [envelope,eventTimes]=downshiftAccent(time,simulation)
% Finite support keeps the accent confined to actual downshifts.
eventTimes=zeros(0,1); durations=zeros(0,1);
if isfield(simulation,'shiftEvents') && istable(simulation.shiftEvents)
    events=simulation.shiftEvents;
    required={'StartTime','FromGear','ToGear','Duration'};
    if all(ismember(required,events.Properties.VariableNames))
        selected=events.ToGear<events.FromGear;
        eventTimes=events.StartTime(selected);
        durations=events.Duration(selected);
    end
end
if isempty(eventTimes) && isfield(simulation,'gear')
    drops=find(diff(simulation.gear(:))<0)+1;
    eventTimes=simulation.time(drops);
    durations=repmat(.25,numel(drops),1);
end
envelope=zeros(size(time));
for index=1:numel(eventTimes)
    if ~isfinite(eventTimes(index)) || ~isfinite(durations(index)), continue; end
    duration=max(.10,min(2,durations(index)));
    age=time-eventTimes(index);
    attack=min(.10,.35*duration); release=min(.15,.4*duration);
    pulse=smoothStep(age/attack).*smoothStep((duration-age)/release);
    envelope=max(envelope,pulse);
end
end

function result=smoothControl(time,target,attack,release)
result=target;
for k=2:numel(target)
    response=release;
    if target(k)>result(k-1), response=attack; end
    blend=1-exp(-(time(k)-time(k-1))/response);
    result(k)=result(k-1)+blend*(target(k)-result(k-1));
end
end

function y=smoothStep(x)
x=min(1,max(0,x)); y=x.^2.*(3-2*x);
end

function clip=atSampleRate(source,fs)
clip=source.audio(:);
if source.Fs~=fs, clip=resample(clip,fs,source.Fs); end
end

function clip=steadyIdleLoop(clip,fs)
% Use a longer loop and level slow recording drift while retaining cam pulses.
clip=clip(max(1,numel(clip)-round(3*fs)+1):end);
window=min(round(.5*fs),numel(clip));
padding=floor(window/2);
wrapped=[clip(end-padding+1:end);clip;clip(1:padding)];
power=movmean(wrapped.^2,window);
power=power(padding+1:padding+numel(clip));
reference=sqrt(mean(clip.^2));
clip=clip./max(sqrt(power),max(eps,.25*reference));
clip=clip/max(sqrt(mean(clip.^2)),eps);
end
function y=repeatReconstruction(clip,count,fs)
% Extend the prepared three-second idle using smooth joins at each repeat.
overlap=min(round(.12*fs),floor(numel(clip)/4));
period=numel(clip)-overlap;
position=mod((0:count-1)',period)+1;
y=clip(position);
if overlap>1
    region=position<=overlap;
    u=(position(region)-1)/(overlap-1);
    blend=.5-.5*cos(pi*u);
    y(region)=clip(period+position(region)).*(1-blend)+clip(position(region)).*blend;
end
end

function [texture,whine]=modelTexture(model,fs,n)
bins=(0:floor(n/2))'*fs/n;
shape=interp1(model.noiseFrequencies,model.noisePSD,bins,'linear',0);
if isfield(model,'noiseMixByFrequency')
    mix=interp1(model.noiseFrequencies,model.noiseMixByFrequency,bins,'linear',0);
    shape=shape.*mix.^2;
end
stream=RandStream('mt19937ar','Seed',42);
spectrum=sqrt(max(shape,0)*fs*n/2).*exp(2i*pi*rand(stream,size(bins)));
spectrum(1)=0;
if mod(n,2)==0
    spectrum(end)=real(spectrum(end));
    complete=[spectrum;conj(spectrum(end-1:-1:2))];
else
    complete=[spectrum;conj(spectrum(end:-1:2))];
end
fullTexture=real(ifft(complete));
weights=zeros(size(bins));
if isfield(model,'residualWhineWeights')
    weights=interp1(model.noiseFrequencies,model.residualWhineWeights,bins,'linear',0);
    weights=max(0,min(1,weights));
end
if mod(n,2)==0
    fullWeights=[weights;weights(end-1:-1:2)];
else
    fullWeights=[weights;weights(end:-1:2)];
end
whine=real(ifft(complete.*fullWeights));
texture=fullTexture-whine;
if isfield(model,'noiseMix')
    texture=texture*model.noiseMix;whine=whine*model.noiseMix;
end
end
