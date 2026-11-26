clc;
clear;
addpath(fullfile(fileparts(fileparts(mfilename('fullpath'))),'internal'));

% Run these checks after changing reconstruction or simulation code.
fs = 24000;
t = (0:fs/2-1)'/fs;
known = .6*cos(2*pi*143.7*t+.4)+.15*cos(2*pi*8345.2*t-1.1);
source = struct('audio',known,'Fs',fs);
fit = reconstructTones(source,8,-45,[30 11000],[0 1 1;.5 1 1],65);
assert(all(isfinite(fit.reconstruction)));
assert(numel(fit.reconstruction)==numel(known));
assert(fit.spectralSimilarity>.95,'Known tones lost their spectral shape.');
assert(all(isfinite(fit.sweep)));
assert(~isempty(fit.tracks),'Tone tracking did not produce tracks.');

silence = reconstructTones(struct('audio',zeros(4000,1),'Fs',fs), ...
    8,-45,[30 11000],[0 1 1;.1 1 1],65);
assert(all(isfinite(silence.reconstruction)));
assert(max(abs(silence.reconstruction))<1e-8);

chirpSource = struct('audio',.6*cos(2*pi*(3000*t+300*t.^2)+.4),'Fs',fs);
fixed = reconstructTones(chirpSource,6,-35,[2000 6000], ...
    [0 1 1;.5 1 1],65,struct('NoiseMix',0,'UseChirps',false));
changing = reconstructTones(chirpSource,6,-35,[2000 6000], ...
    [0 1 1;.5 1 1],65,struct('NoiseMix',0));
assert(changing.fitSNRdB>fixed.fitSNRdB+3,'Chirp fitting did not improve a rising tone.');
assert(abs(median(changing.tracks.ChirpHzPerSec)-600)<5);

% Recover local amplitude variation, including the isolated candidate stem.
amplitudeSource=struct('audio',(.1+.8*t).*cos(2*pi*300*t+.3),'Fs',fs);
amOptions=struct('NoiseMix',0,'HighNoiseMix',0,'ResidualPasses',0, ...
    'UseMultiband',false,'UseAmplitudeModulation',false);
flatAmplitude=reconstructTones(amplitudeSource,4,-40,[30 1500], ...
    [0 1 1;.5 1 1],65,amOptions);
amOptions.UseAmplitudeModulation=true;
varyingAmplitude=reconstructTones(amplitudeSource,4,-40,[30 1500], ...
    [0 1 1;.5 1 1],65,amOptions);
assert(norm(varyingAmplitude.reconstruction-amplitudeSource.audio)< ...
    norm(flatAmplitude.reconstruction-amplitudeSource.audio));
amCandidates=candidateComponents(varyingAmplitude);
assert(norm(amCandidates.components.engine-varyingAmplitude.reconstruction)<1e-5);
assert(norm(amCandidates.components.unassigned)<1e-5);
boundaryFs=48000;
boundaryTime=(0:boundaryFs/4-1)'/boundaryFs;
for boundaryHz=[1499 1500 1501]
boundarySignal=.5*cos(2*pi*boundaryHz*boundaryTime+.2);
boundaryFit=reconstructTones(struct('audio',boundarySignal,'Fs',boundaryFs), ...
    4,-40,[30 16000],[0 1 1;.25 1 1],65, ...
    struct('LowBandTones',4,'HighBandTones',4,'ResidualPasses',0,'NoiseMix',0));
assert(abs(rms(boundaryFit.reconstruction)/rms(boundarySignal)-1)<.005);
end

for preset = ["Slow acceleration","Flooring","Up and down"]
    timeline = simulateEngine(preset,struct('duration',12));
    drive = timeline.time<=timeline.inputDuration;
    assert(all(timeline.rpm(drive)>=800 & timeline.rpm(drive)<=6500));
    assert(abs(timeline.rpm(end)-800)<1 && timeline.throttle(end)==0);
    assert(timeline.endTime>timeline.inputDuration);
    assert(timeline.gear(end)==1);
    assert(all(timeline.gear>=1 & timeline.gear<=8));
    [audio,rate] = renderEngineSimulation(fit,timeline,struct('referenceRPM',3000));
    assert(numel(audio)==round(timeline.time(end)*rate) && all(isfinite(audio)));
    assert(max(abs(audio))<=1+eps);
end
extended = simulateEngine([0 1;3 1],struct('duration',3, ...
    'initialRPM',10000,'maxRPM',11000,'shiftRPM',10500,'initialGear',10,'gearCount',10));
assert(any(extended.rpm>=10000) && all(extended.gear==10));
rpmDefaults=engineRPMDefaults;
assert(contains(extended.warning,num2str(rpmDefaults.hellcatMaxRPM)) && contains(extended.warning,'eight'));

% Gentle driving shifts early; custom coasting downshifts inside the authored
% duration, with continuous speed and no hidden brake application.
gentleDrive=simulateEngine([0 .2;60 .2],struct('duration',60));
expectedStart=gentleDrive.rpm(1)*60/(gentleDrive.gearRatios(1)* ...
    gentleDrive.options.finalDriveRatio*gentleDrive.options.tireRevolutionsPerMile);
assert(abs(gentleDrive.vehicleSpeed(1)/.44704-expectedStart)<1e-10);
assert(gentleDrive.gear(end)>1 && gentleDrive.rpm(end)<3000);
assert(max(gentleDrive.rpm)<3200);
customCoast=simulateEngine([0 1;12 1;12.1 0;90 0],struct('duration',90));
assert(customCoast.time(end)==90 && any(diff(customCoast.gear)<0));
assert(customCoast.gear(end)==1 && abs(customCoast.rpm(end)-800)<1);
assert(max(diff(customCoast.vehicleSpeed(customCoast.throttle==0)))<=1e-10);
assert(max(abs(diff(customCoast.vehicleSpeed)))<.25);
% Shift duration uses a frozen left-hand estimate, not the new ratio drop.
fastDrive=simulateEngine([0 1;20 1],struct('duration',20));
assert(gentleDrive.shiftEvents.Duration(1)>.6);
assert(abs(fastDrive.shiftEvents.Duration(1)-.18)<1e-12);
firstShift=gentleDrive.shiftEvents.StartTime(1);
futureChange=simulateEngine([0 .2;firstShift+.04 .2;firstShift+.05 1;60 1],struct('duration',60));
assert(isequal(gentleDrive.shiftEvents(1,:),futureChange.shiftEvents(1,:)));

% Compare response at different shaft speeds in the same gear and throttle.
slopes = zeros(1,2);
for k=1:2
    startRPM = [3000 5800];
    response = simulateEngine([0 1;.2 1],struct('duration',.2, ...
        'initialRPM',startRPM(k),'autoShift',false));
    slopes(k) = (response.rpm(response.inputEndIndex)-response.rpm(1))/.2;
end
assert(slopes(2)<slopes(1),'High-RPM acceleration should flatten under rising load.');
custom = simulateEngine([0 1;1 .5],struct('duration',1,'rpmPoints',[0 1000;1 3000]));
assert(custom.rpm(custom.inputEndIndex)==3000 && custom.endTime==1);
edgeShift = simulateEngine([0 1;.1 1],struct('duration',.1,'initialRPM',6250,'presetRelease',true));
edgeIndex = find(edgeShift.time>.1,1);
assert(abs(edgeShift.shiftGain(edgeIndex)-edgeShift.shiftGain(edgeIndex-1))<.2);

folder = engineAudioFolder();
[realFit,section] = runEnginePreview(fullfile(folder,'sounds.mp3'), ...
    [0 3.2],48,-55,[30 20000],[0 1 1;3.2 1 1],65);
assert(numel(realFit.reference)==numel(realFit.reconstruction));
assert(all(isfinite(realFit.reconstruction)));
assert(realFit.spectralSimilarity>.85);
for k=1:numel(realFit.fitDiagnostics)
    assert(all(diff(realFit.fitDiagnostics(k).frameResidualRMSByPass,1,2)<=1e-8,'all'));
end
assert(norm(realFit.components.engine+realFit.components.whine+ ...
    realFit.components.unassigned-realFit.reconstruction)<1e-10);
soloTimeline=simulateEngine([0 .5;1 .5],struct('duration',1));
summed=zeros(round(realFit.Fs),1);
for group=["engine","whine","unassigned"]
    solo=renderEngineSimulation(realFit,soloTimeline,struct('component',group));
    assert(all(isfinite(solo)));
    summed=summed+solo;
end
full=renderEngineSimulation(realFit,soloTimeline);
assert(norm(full-summed)<1e-8);
% Releasing a high-RPM engine should reduce load sound without a 15 dB cliff.
levelModel=struct('Fs',16000,'tones',table(200,.2,0, ...
    'VariableNames',{'Hz','Amplitude','PhaseRad'}));
levelTimeline=struct('time',[0;1],'rpm',[5500;5500], ...
    'throttle',[1;1],'shiftGain',[1;1]);
loaded=renderEngineSimulation(levelModel,levelTimeline,struct('noiseLevel',0));
levelTimeline.throttle=[0;0];
coasting=renderEngineSimulation(levelModel,levelTimeline,struct('noiseLevel',0));
ratio=rms(coasting(1000:end-1000))/rms(loaded(1000:end-1000));
assert(ratio>.45 && ratio<.65);

for mode = ["reference","reconstruction","steady","sweep","compare"]
    [buffer,boundaries] = previewAudio(realFit,mode,.25);
    assert(all(isfinite(buffer)) && max(abs(buffer))<=.25+eps);
    assert(boundaries.syntheticTailSeconds==0);
    for k = 1:numel(boundaries.segments)
        boundary = boundaries.segments(k);
        original = realFit.(boundary.kind);
        count = boundary.transitionStartSample-boundary.originalStartSample;
        indices = boundary.originalStartSample+(0:count-1);
        assert(isequal(buffer(indices),original(1:count)*boundaries.playbackGain));
        assert(all(buffer(boundary.stoppedSample:boundary.shutdownEndSample)==0));
    end
end
[emptyBuffer,emptyMeta] = previewAudio(realFit,"none",.25);
assert(isempty(emptyBuffer) && isempty(emptyMeta.segments));
for mode = ["reference","steady","sweep"]
    [silentBuffer,~] = previewAudio(silence,mode,.25);
    assert(all(isfinite(silentBuffer)) && max(abs(silentBuffer))<1e-10);
end
fprintf('Tone, silence, preset, extended RPM/gear, and recording checks passed.\n');
fprintf('Preset coast, unmodified preview buffers, and custom duration checks passed.\n');
fprintf('Recording spectral similarity %.3f, waveform fit %.2f dB.\n', ...
    realFit.spectralSimilarity,realFit.fitSNRdB);

% Auxiliary recordings are reconstructed and cached; zero-pedal starts prepend.
auxiliary=buildAuxiliarySounds(folder);
cachedAuxiliary=buildAuxiliarySounds(folder);
assert(cachedAuxiliary.startup.cacheHit && cachedAuxiliary.idle.cacheHit);
assert(auxiliary.startup.reconstructed && auxiliary.idle.reconstructed);
idleTimeline=simulateEngine([0 0;8 0],struct('duration',8));
[idleAudio,idleRate,idleDiagnostics]=renderEngineSimulation(realFit,idleTimeline, ...
    struct('auxiliarySounds',auxiliary));
assert(idleDiagnostics.startupDuration>4 && max(idleDiagnostics.idleBlend)>.99);
assert(abs(idleDiagnostics.startupHandoffDuration-.75)<1/idleRate);
assert(abs(idleDiagnostics.startupIdleOnsetSeconds-.8)<1/idleRate);
assert(idleDiagnostics.startupIdleFadeSeconds>4);
assert(idleDiagnostics.idleFadeInSeconds==7);
assert(idleDiagnostics.idleBlend(1)>0 && idleDiagnostics.idleBlend(1)<.7);
assert(max(abs(diff(idleDiagnostics.prefixIdleBlend)))<.001);
assert(max(idleDiagnostics.idleBoost)>1);
settledIdleGain=idleDiagnostics.idleGain(idleDiagnostics.idleBlend>=1-1e-12);
assert(~isempty(settledIdleGain) && max(settledIdleGain)-min(settledIdleGain)<1e-10);
assert(numel(idleAudio)==round(8*idleRate)+idleDiagnostics.startupSampleCount);
nonzeroTimeline=simulateEngine([0 .5;1 .5], ...
    struct('duration',1,'initialGear',2,'initialRPM',3000));
[~,~,nonzeroDiagnostics]=renderEngineSimulation(realFit,nonzeroTimeline, ...
    struct('auxiliarySounds',auxiliary));
assert(nonzeroDiagnostics.startupDuration==0 && all(nonzeroDiagnostics.idleBlend==0));
highRPMTimeline=struct('time',[0;1],'rpm',[1700;1700],'gear',[1;1], ...
    'throttle',[0;0],'shiftGain',[1;1]);
[~,~,highRPMDiagnostics]=renderEngineSimulation(realFit,highRPMTimeline, ...
    struct('auxiliarySounds',auxiliary));
assert(all(highRPMDiagnostics.idleBlend==0));
% Steady RPM, rather than throttle/gear or elapsed time, sets the cam layer.
lowRPMOverlay=struct('time',[0;2;3;8],'rpm',804*ones(4,1), ...
    'gear',2*ones(4,1),'throttle',[.1;.1;.2;.2],'shiftGain',ones(4,1));
[overlayAudio,~,overlayDiagnostics]=renderEngineSimulation(realFit,lowRPMOverlay, ...
    struct('auxiliarySounds',auxiliary));
assert(all(overlayDiagnostics.idleBlend>.98));
assert(max(overlayDiagnostics.idleGain)-min(overlayDiagnostics.idleGain)<1e-10);
withoutChop=renderEngineSimulation(realFit,lowRPMOverlay, ...
    struct('auxiliarySounds',auxiliary,'idleStrength',0));
assert(norm(overlayAudio-withoutChop)>.01);
% Verify the fade in rendered samples, not just its control envelope. Undo
% each render's single global headroom gain before isolating the idle layer.
fadeTimeline=struct('time',[0;2;2.5;4.5;5;7;7.5;9.5], ...
    'rpm',[800;800;1150;1150;1490;1490;1500;1500], ...
    'throttle',.15*ones(8,1),'gear',ones(8,1),'shiftGain',ones(8,1));
[fadeAudio,fadeRate,fadeDiagnostics]=renderEngineSimulation(realFit,fadeTimeline, ...
    struct('auxiliarySounds',auxiliary));
[baseAudio,~,baseDiagnostics]=renderEngineSimulation(realFit,fadeTimeline, ...
    struct('auxiliarySounds',auxiliary,'idleStrength',0));
isolatedIdle=fadeAudio/fadeDiagnostics.normalizationGain- ...
    baseAudio/baseDiagnostics.normalizationGain;
fadeTime=(0:numel(isolatedIdle)-1)'/fadeRate;
measuredIdleRMS=zeros(1,4);
for k=1:4
    interval=[.5 1.5;3 4;5.5 6.5;8 9];
    region=fadeTime>=interval(k,1) & fadeTime<interval(k,2);
    measuredIdleRMS(k)=sqrt(mean(isolatedIdle(region).^2));
end
assert(measuredIdleRMS(2)/measuredIdleRMS(1)>.24 && ...
    measuredIdleRMS(2)/measuredIdleRMS(1)<.30);
assert(measuredIdleRMS(3)/measuredIdleRMS(1)>.0035 && ...
    measuredIdleRMS(3)/measuredIdleRMS(1)<.0055);
assert(measuredIdleRMS(4)<.001*measuredIdleRMS(1));
fprintf('Measured curved idle amplitude: full at 800, 27%% at 1150, 0.45%% at 1490, silent at 1500 RPM.\n');
idleSum=zeros(size(idleAudio));
for group=["engine","whine","unassigned"]
    [stem,~,stemDiagnostics]=renderEngineSimulation(realFit,idleTimeline, ...
        struct('auxiliarySounds',auxiliary,'component',group));
    assert(stemDiagnostics.startupSampleCount==idleDiagnostics.startupSampleCount);
    if group~="engine",assert(all(stem(1:stemDiagnostics.startupSampleCount)==0));end
    idleSum=idleSum+stem;
end
assert(norm(idleSum-idleAudio)<1e-8);
% A low pedal step should blend startup and release the idle floor gently;
% flooring should retain the short startup handoff.
gentleLaunch=simulateEngine([0 0;.01 .2;12 .2],struct('duration',12));
fastLaunch=simulateEngine([0 0;.01 1;12 1],struct('duration',12));
[~,~,gentleHandoff]=renderEngineSimulation(realFit,gentleLaunch,struct('auxiliarySounds',auxiliary));
[~,~,fastHandoff]=renderEngineSimulation(realFit,fastLaunch,struct('auxiliarySounds',auxiliary));
assert(gentleHandoff.startupHandoffDuration>1);
assert(abs(fastHandoff.startupHandoffDuration-.08)<1/realFit.Fs);
assert(gentleLaunch.driveLaunchTransitionBand(find(gentleLaunch.rpm>801,1))>300);
assert(fastLaunch.driveLaunchTransitionBand(find(fastLaunch.rpm>801,1))<60);
referenceTimeline=simulateEngine('Challenger reference',struct('presetRelease',true));
assert(referenceTimeline.rpm(1)==1500 && sum(diff(referenceTimeline.gear)>0)==4);
assert(abs(referenceTimeline.time(end)-3.2)<.01);
for name=["Startup","Idle"]
    noCoast=simulateEngine(name,struct('presetRelease',true));
    assert(noCoast.time(end)<=12 && all(noCoast.throttle==0));
end
fprintf('Reconstructed startup, idle gating, cache, solo alignment and reference-shift checks passed.\n');
% Downshift emphasis is confined to whine and the explicit unassigned option
% changes the All mix without removing access to the unassigned solo.
downshiftCase=simulateEngine([0 .5;4 .5],struct('duration',4, ...
    'rpmPoints',[0 3000;4 3000],'gearPoints',[0 3;2 2;4 2]));
[~,~,neutralDownshift]=renderEngineSimulation(realFit,downshiftCase,struct('downshiftWhineStrength',0));
[~,~,accentDownshift]=renderEngineSimulation(realFit,downshiftCase,struct('downshiftWhineStrength',.5));
assert(isequal(neutralDownshift.engineLevel,accentDownshift.engineLevel));
assert(max(accentDownshift.downshiftWhineGain)>1.45);
assert(all(accentDownshift.downshiftWhineGain(accentDownshift.controlTime<2)==1));
assert(all(accentDownshift.downshiftWhineGain(accentDownshift.controlTime>2.8)==1));
cleanMix=renderEngineSimulation(realFit,downshiftCase,struct('includeUnassigned',false));
cleanEngine=renderEngineSimulation(realFit,downshiftCase,struct('includeUnassigned',false,'component','engine'));
cleanWhine=renderEngineSimulation(realFit,downshiftCase,struct('includeUnassigned',false,'component','whine'));
assert(norm(cleanMix-cleanEngine-cleanWhine)<1e-8);
fprintf('Downshift whine emphasis and optional unassigned-mix checks passed.\n');
% Noise spectra, rather than just their overall gain, follow the source RPM
% map. A deliberately separated low/high-band source makes this measurable.
textureRate=8000;stream=RandStream('mt19937ar','Seed',73);
lowNoise=bandpass(randn(stream,16000,1),[300 700],textureRate);
highNoise=bandpass(randn(stream,16000,1),[2200 2800],textureRate);
textureSource=struct('Fs',textureRate,'residual',[lowNoise;highNoise], ...
    'model',struct('noiseFrequencies',[0;4000],'noiseMixByFrequency',[1;1]));
sourcePath=struct('sourceTime',[0;1.9;2.1;4],'sourcePitch',[.3;.3;.8;.8]);
textureTime=(0:31999)'/textureRate;
textureRPM=900+1500*double(textureTime>=2);
[changingNoise,assignedNoise,textureInfo]=renderEngineTexture(textureSource,textureTime,textureRPM, ...
    struct('referenceRPM',3000),sourcePath);
assert(textureInfo.used && all(assignedNoise==0));
firstNoise=changingNoise(textureTime>.3 & textureTime<1.7);
lastNoise=changingNoise(textureTime>2.3 & textureTime<3.7);
assert(bandpower(firstNoise,textureRate,[300 700])>20*bandpower(firstNoise,textureRate,[2200 2800]));
assert(bandpower(lastNoise,textureRate,[2200 2800])>20*bandpower(lastNoise,textureRate,[300 700]));
repeatNoise=renderEngineTexture(textureSource,textureTime,textureRPM,struct('referenceRPM',3000),sourcePath);
assert(isequal(changingNoise,repeatNoise));
% Unassigned gain is independent; engine/whine controls and the shared
% normalization convention remain unchanged when it is muted.
[mutedUnassigned,~,mutedInfo]=renderEngineSimulation(realFit,downshiftCase, ...
    struct('component','unassigned','unassignedStrength',0));
assert(all(mutedUnassigned==0) && all(mutedInfo.unassignedLevel==0));
sameFeatures=engineCalibrationFeatures(realFit.reconstruction,realFit.Fs,3.2);
sameSections=engineCalibrationSections(sameFeatures,sameFeatures);
assert(all(sameSections.ShapeError_dB==0) && all(sameSections.RidgeError_semitones==0));
fprintf('RPM-conditioned noise spectra, deterministic rendering, unassigned gain and section diagnostics passed.\n');
% Absolute source RPM must use the same normalization as simulated RPM,
% including when the reference changes and invalidates the oscillator cache.
sourceClock=(0:.04:2)';sourceSpeed=800+2600*sourceClock;
mappingFit=struct('Fs',8000,'tones',table(200,.2,0, ...
    'VariableNames',{'Hz','Amplitude','PhaseRad'}));
mappingFit.tracks=table(sourceClock,4*sourceSpeed/60,.2*ones(size(sourceClock)), ...
    repmat("engine",size(sourceClock)),'VariableNames',{'Time','Hz','Amplitude','CandidateGroup'});
mappingDrive=struct('time',sourceClock,'rpm',sourceSpeed,'gear',ones(size(sourceClock)), ...
    'throttle',ones(size(sourceClock)),'shiftGain',ones(size(sourceClock)));
mappingOptions=struct('sourceRPMTime',sourceClock,'sourceRPMValues',sourceSpeed, ...
    'referenceRPM',800,'noiseLevel',0,'engineRPMExponent',0);
[mappedA,~,mappingInfo]=renderEngineSimulation(mappingFit,mappingDrive,mappingOptions);
assert(max(mappingInfo.evolution.sourcePitch)>7.4);
for referenceValue=[3000 5000]
    mappingOptions.referenceRPM=referenceValue;
    mappedB=renderEngineSimulation(mappingFit,mappingDrive,mappingOptions);
    assert(norm(mappedA-mappedB)/norm(mappedA)<1e-8);
end
mappingOptions.spectralEvolution=0;mappingOptions.referenceRPM=800;
mappedStatic=renderEngineSimulation(mappingFit,mappingDrive,mappingOptions);
mappingOptions.referenceRPM=5000;
alternateStatic=renderEngineSimulation(mappingFit,mappingDrive,mappingOptions);
assert(norm(mappedStatic-alternateStatic)/norm(mappedStatic)<1e-8);
assert(strlength(engineRecordingPath(fullfile(folder,'RTidle.wav')))>0);
% A neutral constant-RPM source retains its original spectral frequency.
neutralFit=mappingFit;neutralFit.tracks.Hz(:)=120;
neutralDrive=mappingDrive;neutralDrive.rpm(:)=800;
neutralAudio=renderEngineSimulation(neutralFit,neutralDrive, ...
    struct('referenceRPM',800,'noiseLevel',0,'engineRPMExponent',0));
[neutralPower,neutralHz]=periodogram(neutralAudio,[],[],8000);
[~,peak]=max(neutralPower);assert(abs(neutralHz(peak)-120)<2);
audioFolder=folder;
rtReference=engineSourceReference(fullfile(audioFolder,'RTidle.wav'),[2 5.2]);
camReference=engineSourceReference(fullfile(audioFolder,'idle.mp3'),[2 5.2]);
roadReference=engineSourceReference(fullfile(folder,'sounds.mp3'),[3.2 5.3]);
assert(rtReference.referenceRPM==1500 && rtReference.anchorPosition=="end");
assert(camReference.referenceRPM==800 && all(camReference.sourceRPMValues==800));
assert(~roadReference.known && isempty(roadReference.sourceRPMValues));
% Related moving engine harmonics alone must not establish blower identity.
probeTime=(0:.05:1)';probeId=repelem((1:3)',numel(probeTime));
probeHz=[200;2400;3200].*(1+.3*probeTime');probeHz=reshape(probeHz',[],1);
probeEvidence=candidateWhineEvidence((1:3)',probeId,repmat(probeTime,3,1), ...
    probeHz,ones(size(probeHz)),1500,2000);
assert(all(probeEvidence.WhineConfidence(2:3)<.6));
fprintf('Consistent source RPM, cache invalidation, neutral pitch, recording anchors and moving-engine harmonic checks passed.\n');
