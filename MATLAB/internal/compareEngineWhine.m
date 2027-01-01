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
% The UI initializes its level and pitch normalization from this anchor.
if isfield(result,'sourceReference') && result.sourceReference.known
    options.referenceRPM=result.sourceReference.referenceRPM;
end
fs=result.Fs;floorHz=max(20,result.candidateGuides(2));
extract=@(a)whineMatchFeatures(a,fs,floorHz,settings.firstPullShiftTimes);
target=extract(result.components.whine);original=extract(result.reference);
% Reuse phase-continuous tones for each order mode. Vary only downstream
% envelopes. The first pull has no startup prefix, release or downshift.
[depth,attack,exponent,gain]=ndgrid([1 .55 .25 0],[.10 .055 .16],[.7 1.4],[1 .78 .95 1.15]);
grid=[depth(:) attack(:) exponent(:) gain(:)];
trials=zeros(3*size(grid,1),5);scores=inf(size(trials,1),1);
bestScore=Inf;index=0;
for mode=0:2
    base=options;base.whineOrderMode=mode;base.whineShiftDepth=0;
    [~,~,d,stems]=renderEngineSimulation(result,timeline,base);
    fixed=stems(:,1)+stems(:,3);
    carrier=stems(:,2)./max(d.whineGain,eps);
    shift=interp1(timeline.time,timeline.shiftGain,d.driveTime,'linear');
    a=min(1,d.pedal/.6).^2;
    for j=1:size(grid,1)
        index=index+1;trials(index,:)=[mode grid(j,:)];
        if mod(index-1,8)==0
            reportProgress(sprintf('Checking whine %d of %d',index,numel(scores)),.08+.75*index/numel(scores));
        end
        trial=struct('whineOrderMode',mode,'whineShiftDepth',grid(j,1), ...
            'whineAttack',grid(j,2),'whinePedalExponent',grid(j,3),'whineReferenceGain',grid(j,4));
        env=trial;env.dynamicWhine=true;env.transientWhineStrength=.35;env.whineRelease=.30;
        level=engineWhineControl(d.controlTime,d.pedal,d.speedFraction,d.shiftControl,d.transientWhineEnvelope,env);
        level=level.*d.whineScale.*(1+(trial.whineReferenceGain-1)*a);
        audio=carrier.*interp1(d.controlTime,level,d.driveTime,'linear').*(1-trial.whineShiftDepth*(1-shift));
        observed=extract(audio);full=fixed+audio;
        [scores(index),terms]=whineMatchScore(target,observed,original,extract(full));
        if index==1
            baseline=audio;baselineFeatures=observed;baselineMix=full;baselineTerms=terms;
        end
        if scores(index)<bestScore && terms.original<=baselineTerms.original
            bestScore=scores(index);best=audio;bestFeatures=observed;bestSettings=trial;
            bestOrders=d.evolution.whineOrders;bestTerms=terms;bestMix=full;
        end
    end
end
% Only retain broad balance correction if a full rerender also improves.
delta=median(target.relativeDB-bestFeatures.relativeDB,2);
delta=max(-4,min(4,delta-median(delta)));
edges=target.bandEdges;
centers=sqrt(edges(1:end-1).*edges(2:end));
trial=bestSettings;
trial.whineEqualizer=fir2(96,[0 centers fs/2]/(fs/2),10.^([0 delta' 0]/20));
tryRender(trial);
reportProgress('Checking crank variation and resonances',.84);
trial=bestSettings;trial.mechanicalDetail=false;
tryRender(trial);
reportProgress('Checking selected render',.86);
[check,~,checkD,checkStems]=renderEngineSimulation(result,timeline,merge(bestSettings));
assert(max(abs(check/checkD.normalizationGain-best))<1e-8,'Whine trial diverged from playback.');
assert(max(abs(sum(checkStems,2)-bestMix))<1e-8,'Full mix diverged from playback.');
reportProgress('Preparing the unfitted second clip…',.87);
[second,fs]=audioread(sourcePath);
second=second(round(bounds(2)*fs)+1:end,:);
gentle=simulateEngine('Slow acceleration',struct('duration',size(second,1)/fs,'presetRelease',false, ...
    'initialRPM',3850,'initialGear',4,'autoShift',false));
gentleOptions=options;gentleOptions.component="all";
gentleBefore=renderEngineSimulation(result,gentle,gentleOptions);
for name=reshape(fieldnames(bestSettings),1,[]),gentleOptions.(name{1})=bestSettings.(name{1});end
gentleAudio=renderEngineSimulation(result,gentle,gentleOptions);
% Timing and gear are unknown in the second clip. Compare average band
% levels only, after selection. No score from this excerpt enters fitting.
heldOut=engineCalibrationFeatures(mean(second,2),fs,size(second,1)/fs);
before=engineCalibrationFeatures(gentleBefore,result.Fs,size(second,1)/fs);
after=engineCalibrationFeatures(gentleAudio,result.Fs,size(second,1)/fs);
transfer=[mean(abs(heldOut.relativeBandPowerDB-before.relativeBandPowerDB)), ...
    mean(abs(heldOut.relativeBandPowerDB-after.relativeBandPowerDB))];
report=struct('settings',bestSettings,'baselineScore',scores(1),'bestScore',bestScore, ...
    'trialScores',scores,'trialSettings',trials,'sourceResult',result,'timeline',timeline, ...
    'reference',result.components.whine,'baseline',baseline,'refined',best,'Fs',result.Fs, ...
    'targetFeatures',target,'baselineFeatures',baselineFeatures,'bestFeatures',bestFeatures, ...
    'whineOrders',bestOrders,'referenceRPM',options.referenceRPM, ...
    'baselineTerms',baselineTerms,'bestTerms',bestTerms,'baselineMix',baselineMix,'bestMix',bestMix, ...
    'transferDB',transfer,'gentleBefore',gentleBefore, ...
    'originalMix',result.reference,'secondClip',mean(second,2),'secondRate',fs,'gentleDemo',gentleAudio);
reportProgress('Whine comparison ready',1);

    function out=merge(choice)
        out=options;
        for field=reshape(fieldnames(choice),1,[]),out.(field{1})=choice.(field{1});end
    end

    function tryRender(choice)
        [~,~,~,parts]=renderEngineSimulation(result,timeline,merge(choice));
        test=extract(parts(:,2));mix=sum(parts,2);
        [score,details]=whineMatchScore(target,test,original,extract(mix));
        if score<bestScore && details.original<=baselineTerms.original
            bestScore=score;best=parts(:,2);bestMix=mix;bestFeatures=test;bestSettings=choice;bestTerms=details;
        end
    end

    function reportProgress(message,fraction)
        if ~isempty(sendProgress)
            sendProgress(struct('Message',char(message),'Fraction',fraction));
        end
    end
end
