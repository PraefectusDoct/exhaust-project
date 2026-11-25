function report=compareEngineWhine(result,sendProgress)
%COMPAREENGINEWHINE A/B whine only on the same estimated first-pull timeline.
if nargin<2,sendProgress=[];end
settings=engineRPMDefaults;
bounds=[0 settings.firstPullDuration];
sourcePath=engineRecordingPath(fullfile(engineAudioFolder(),'sounds.mp3'));
reportProgress('Preparing Challenger reference…',.03);
if isempty(result) || ~isfield(result,'sourcePath') || ~strcmpi(result.sourcePath,sourcePath) || ...
        any(abs(result.sourceBounds(:)-bounds(:))>2/result.Fs)
    [result,~]=runEnginePreview(sourcePath,bounds,48,-55,[30 20000], ...
        [0 1 1;bounds(2) 1 1],65);
end
if ~any(result.components.whine)
    error('The reference has no audible whine candidate at the current separation settings.');
end
if result.candidateGuides(2)>=min(9000,.48*result.Fs)
    error('Set the whine floor below the upper comparison band.');
end
timeline=simulateEngine('Challenger reference',struct('duration',bounds(2), ...
    'initialRPM',settings.firstPullInitialRPM,'referenceShiftTimes',settings.firstPullShiftTimes));
options=engineSourceOptions(result,struct('component',"whine",'spectralEvolution',1));
target=features(result.components.whine,result.Fs,result.candidateGuides(2));
% The first pull has no clean pedal release. Keep release and downshift
% controls unchanged. Test a shallower shift dip and faster onset separately.
trials=[0 .7 .10 1; 1 .7 .10 1; 2 .7 .10 1; 0 1.4 .06 .55; ...
        1 1.4 .06 .55; 2 1.4 .06 .55; 0 .7 .10 .25; 1 .7 .10 .25; 2 .7 .10 .25];
scores=inf(size(trials,1),1);
bestScore=inf;
for k=1:size(trials,1)
    reportProgress(sprintf('Comparing whine model %d of %d…',k,size(trials,1)),.1+.72*k/size(trials,1));
    trial=struct('whineOrderMode',trials(k,1),'whinePedalExponent',trials(k,2), ...
        'whineAttack',trials(k,3),'whineShiftDepth',trials(k,4));
    trialOptions=options;
    for name=reshape(fieldnames(trial),1,[]),trialOptions.(name{1})=trial.(name{1});end
    [audio,~,diagnostics]=renderEngineSimulation(result,timeline,trialOptions);
    audio=audio/max(diagnostics.normalizationGain,eps);
    observed=features(audio,result.Fs,result.candidateGuides(2));
    scores(k)=compareFeatures(target,observed);
    if k==1
        baseline=audio;baselineFeatures=observed;
    end
    if scores(k)<bestScore
        bestScore=scores(k);best=audio;bestFeatures=observed;bestSettings=trial;
        bestOrders=diagnostics.evolution.whineOrders;
    end
end
% Test a broad, bounded tonal-balance correction after fixing the timing.
% Center the gains so the EQ trial changes balance rather than overall level.
delta=median(target.relativeDB-bestFeatures.relativeDB,2);
delta=max(-4,min(4,delta-median(delta)));
edges=target.bandEdges;
centers=sqrt(edges(1:end-1).*edges(2:end));
equalizer=fir2(96,[0 centers result.Fs/2]/(result.Fs/2), ...
    10.^([0 delta' 0]/20));
delay=(numel(equalizer)-1)/2;
equalized=fftfilt(equalizer,[best;zeros(delay,1)]);
equalized=equalized(delay+(1:numel(best)));
eqFeatures=features(equalized,result.Fs,result.candidateGuides(2));
score=compareFeatures(target,eqFeatures);
if score<bestScore
    best=equalized;bestFeatures=eqFeatures;bestScore=score;
    bestSettings.whineEqualizer=equalizer;
end
% A small, bounded absolute level correction follows shape matching.
bestSettings.whineReferenceGain=min(1.45,max(.65,rms(result.components.whine)/max(rms(best),eps)));
best=best*bestSettings.whineReferenceGain;
reportProgress('Preparing the unfitted second clip…',.87);
[second,fs]=audioread(sourcePath);
second=second(round(bounds(2)*fs)+1:end,:);
gentle=simulateEngine('Slow acceleration',struct('duration',bounds(2),'presetRelease',false, ...
    'initialRPM',3850,'initialGear',4,'autoShift',false));
gentleOptions=options;gentleOptions.component="all";
for name=reshape(fieldnames(bestSettings),1,[]),gentleOptions.(name{1})=bestSettings.(name{1});end
gentleAudio=renderEngineSimulation(result,gentle,gentleOptions);
report=struct('settings',bestSettings,'baselineScore',scores(1),'bestScore',bestScore, ...
    'trialScores',scores,'trialSettings',trials,'sourceResult',result,'timeline',timeline, ...
    'reference',result.components.whine,'baseline',baseline,'refined',best,'Fs',result.Fs, ...
    'targetFeatures',target,'baselineFeatures',baselineFeatures,'bestFeatures',bestFeatures, ...
    'whineOrders',bestOrders,'referenceRPM',options.referenceRPM, ...
    'secondClip',mean(second,2),'secondRate',fs,'gentleDemo',gentleAudio);
reportProgress('Whine comparison ready',1);

    function reportProgress(message,fraction)
        if ~isempty(sendProgress)
            sendProgress(struct('Message',char(message),'Fraction',fraction));
        end
    end
end

function data=features(audio,fs,minHz)
% Fixed-clock PSD. Use relative dB so that a louder stem cannot win by gain.
width=round(.05*fs);
[~,frequency,time,power]=spectrogram(audio,hann(width,'periodic'), ...
    round(.8*width),2^nextpow2(width),fs,'psd');
edges=logspace(log10(minHz),log10(min(14000,.48*fs)),19);
pooled=zeros(numel(edges)-1,numel(time));
for k=1:size(pooled,1)
    bins=frequency>=edges(k) & frequency<edges(k+1);
    pooled(k,:)=sum(power(bins,:),1);
end
total=sum(pooled,1);
scale=max(mean(total),realmin);
band=frequency>=minHz & frequency<=min(9000,.48*fs);
frequency=frequency(band);
[~,index]=max(power(band,:),[],1);
data=struct('time',time,'relativeDB',10*log10(max(pooled/scale,1e-6)), ...
    'levelDB',10*log10(max(total/scale,1e-6)),'ridgeHz',reshape(frequency(index),1,[]), ...
    'frameWeight',total/max(max(total),eps),'bandEdges',edges);
end

function score=compareFeatures(reference,test)
active=reference.frameWeight>=.015;
if ~any(active),error('The whine candidate has too little energy in the comparison band.');end
weights=sqrt(reference.frameWeight(active));weights=weights/sum(weights);
shape=mean(min(28,abs(reference.relativeDB(:,active)-test.relativeDB(:,active))),1);
level=min(30,abs(reference.levelDB(active)-test.levelDB(active)));
ridge=min(18,12*abs(log2(reference.ridgeHz(active)./test.ridgeHz(active))));
score=sum(weights.*(.50*shape+.35*level+.15*ridge));
end
