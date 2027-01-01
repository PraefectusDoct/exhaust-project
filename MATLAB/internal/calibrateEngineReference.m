function report = calibrateEngineReference(result,sourcePath,options)
%CALIBRATEENGINEREFERENCE Compare bounded mixes against only the first clip.
% report = calibrateEngineReference(result,sourcePath,options) evaluates a
% bounded coarse and fine spectral/trajectory search. Pass [] for the FIRST clip.
% Supplied models need matching source provenance; otherwise the first clip
% is fitted internally. This helper never fits or evaluates the second clip.
% Candidate and reference RMS are normalized before matching multiresolution
% spectral shape, ridges, envelopes, modulation and transient timing.
% Timings are an illustrative four-shift template, not measured telemetry.
% Nothing is exported or applied to global/default playback settings.
    if nargin<1, result = []; end
    if nargin<2 || isempty(sourcePath)
        sourcePath = fullfile(engineAudioFolder(),'sounds.mp3');
    end
    if nargin<3, options = struct; end
    rpmDefaults=engineRPMDefaults;
    defaults = struct('sourceBounds',[0 3.2], ...
        'shiftTimes',rpmDefaults.firstPullShiftTimes, ...
        'engineStrengthGrid',[.8 1 1.2], ...
        'whineStrengthGrid',[.35 .6 .85], ...
        'rpmSensitivityGrid',[.65 .8 1], ...
        'referenceRPM',rpmDefaults.manualReferenceRPM,'noiseLevel',1);
    fields = fieldnames(defaults);
    for k = 1:numel(fields)
        if ~isfield(options,fields{k}), options.(fields{k}) = defaults.(fields{k}); end
    end
    bounds = options.sourceBounds(:)';
    validateattributes(bounds,{'numeric'},{'real','finite','numel',2});
    if any(abs(bounds-[0 3.2])>1e-9)
        error('The four-shift calibration profile requires the complete first interval [0 3.2] seconds; subranges and the second clip are unsupported.');
    end
    gridFields = {'engineStrengthGrid','whineStrengthGrid','rpmSensitivityGrid'};
    for k = 1:numel(gridFields)
        validateattributes(options.(gridFields{k}),{'numeric'}, ...
            {'vector','real','finite','nonempty','nonnegative'});
    end
    info = audioinfo(sourcePath);
    if info.TotalSamples/info.SampleRate<3.2
        error('Calibration requires the complete first 3.2 seconds of the source recording.');
    end
    sourcePath = engineRecordingPath(sourcePath);
    modelVerified = matchingProvenance(result,sourcePath,bounds,info.SampleRate);
    modelRefitted = ~modelVerified;
    if ~modelVerified
        refinement = struct('LowBandTones',48,'HighBandTones',64, ...
            'ResidualPasses',2,'UseAmplitudeModulation',true, ...
            'NoiseMix',.25,'HighNoiseMix',.6);
        result = runEnginePreview(sourcePath,bounds,48,-55,[30 20000], ...
            [0 1 1;3.2 1 1],65,refinement);
        modelVerified = matchingProvenance(result,sourcePath,bounds,info.SampleRate);
        if ~modelVerified, error('First-clip model provenance could not be verified.'); end
    end
    lastSample = min(info.TotalSamples,floor(bounds(2)*info.SampleRate));
    firstSample = floor(bounds(1)*info.SampleRate)+1;
    if lastSample<=firstSample, error('First-clip calibration interval is too short.'); end
    [reference,referenceFs] = audioread(sourcePath,[firstSample lastSample]);
    reference = mean(reference,2);
    duration = numel(reference)/referenceFs;
    simulationOptions = struct('duration',duration,'initialRPM',rpmDefaults.firstPullInitialRPM, ...
        'initialGear',1,'presetRelease',false,'referenceShiftTimes',options.shiftTimes);
    validateattributes(options.shiftTimes,{'numeric'}, ...
        {'vector','numel',4,'real','finite','positive','increasing'});
    if options.shiftTimes(1)<=.1 || options.shiftTimes(end)>=duration-.02 || any(diff(options.shiftTimes)<.12)
        error('Use four distinct estimated shift times strictly inside the first 3.2 seconds.');
    end
    sourceSimulation=simulateEngine('Challenger reference',simulationOptions);
    referenceFeatures = engineCalibrationFeatures(result.reconstruction,result.Fs,duration);
    names = {'engineStrength','whineStrength','rpmSensitivity','referenceRPM', ...
        'engineRPMExponent','whineRPMExponent','transientWhineStrength', ...
        'whineAttack','whineRelease','shiftOffset','shiftScale', ...
        'unassignedStrength','unassignedPitchSensitivity','unassignedRPMExponent'};
    limits = [0 2;0 2;.4 1.3;1500 5000;-.25 .75;-1 .5;0 2;.02 .3;.08 .6;-.18 .18;.85 1.1;0 3;0 1.5;-1 1];
    steps = [.25 .20 .15 500 .20 .25 .4 .06 .12 .07 .06 .25 .15 .2];
    settings = struct('engineStrength',1,'whineStrength',1,'rpmSensitivity',1, ...
        'referenceRPM',options.referenceRPM,'noiseLevel',options.noiseLevel, ...
        'engineRPMExponent',.2,'whineRPMExponent',-.5,'transientWhineStrength',.35, ...
        'whineAttack',.10,'whineRelease',.30,'shiftOffset',0,'shiftScale',1, ...
        'spectralEvolution',1,'component','all','includeAuxiliary',false, ...
        'textureEvolution',true,'unassignedStrength',1,'unassignedPitchSensitivity',1, ...
        'unassignedRPMExponent',0);
    settings.sourceRPMTime=sourceSimulation.time;
    settings.sourceRPMValues=sourceSimulation.rpm;
    settings.sourceGearTime=sourceSimulation.time;
    settings.sourceGearValues=sourceSimulation.gear;
    if isfield(result,'sourceReference') && isequal(options.shiftTimes(:),rpmDefaults.firstPullShiftTimes(:)) ...
            && ~isempty(result.sourceReference.sourceRPMTime)
        settings.sourceRPMTime=result.sourceReference.sourceRPMTime;
        settings.sourceRPMValues=result.sourceReference.sourceRPMValues;
    end
    if isfield(options,'baselineSettings'), settings=mergeSettings(settings,options.baselineSettings); end
    maxEvaluations=120;
    if isfield(options,'maxEvaluations'), maxEvaluations=options.maxEvaluations; end
    validateattributes(maxEvaluations,{'numeric'},{'scalar','integer','finite','>=',1,'<=',500});
    rounds=4;
    if isfield(options,'refinementRounds'), rounds=options.refinementRounds; end
    validateattributes(rounds,{'numeric'},{'scalar','integer','finite','>=',0,'<=',8});
    baselineSettings=settings;
    historyParameters=zeros(maxEvaluations,numel(names));
    historyScores=inf(maxEvaluations,1); historyBestScores=historyScores;
    historyTerms=nan(maxEvaluations,6);
    historyAccepted=false(maxEvaluations,1); historyPhase=strings(maxEvaluations,1);
    testedCount=0; bestScore=Inf; bestSettings=settings; bestFeatures=[]; bestTerms=[];
    bestSimulation=[];
    evaluate(settings,'baseline');
    baselineScore=historyScores(1); baselineTerms=bestTerms;baselineFeatures=bestFeatures;
    if isfield(options,'initialSettings') && testedCount<maxEvaluations
        evaluate(mergeSettings(settings,options.initialSettings),'initial');
    end
    [engine,whine,sensitivity]=ndgrid(options.engineStrengthGrid, ...
        options.whineStrengthGrid,options.rpmSensitivityGrid);
    for k=1:numel(engine)
        if testedCount>=maxEvaluations, break; end
        candidate=baselineSettings;
        candidate.engineStrength=engine(k); candidate.whineStrength=whine(k);
        candidate.rpmSensitivity=sensitivity(k);
        evaluate(candidate,'coarse');
    end
    for roundIndex=1:rounds
        for parameter=1:numel(names)
            if testedCount>=maxEvaluations, break; end
            anchor=bestSettings;
            for direction=[-1 1]
                if testedCount>=maxEvaluations, break; end
                candidate=anchor;
                candidate.(names{parameter})=max(limits(parameter,1),min(limits(parameter,2), ...
                    anchor.(names{parameter})+direction*steps(parameter)/2^(roundIndex-1)));
                if candidate.(names{parameter})==anchor.(names{parameter}), continue; end
                evaluate(candidate,sprintf('refine%d',roundIndex));
            end
        end
    end
    rows=1:testedCount;
    tested=array2table([historyParameters(rows,:) historyScores(rows) historyTerms(rows,:)], ...
        'VariableNames',[names {'score','spectralShape','meanSpectrum','toneTrajectories', ...
        'temporalEnvelope','modulation','shiftTiming'}]);
    tested.accepted=historyAccepted(rows); tested.phase=historyPhase(rows);
    tested.bestSoFar=historyBestScores(rows);
    report=struct('baselineScore',baselineScore,'bestScore',bestScore, ...
        'baselineSettings',baselineSettings,'settings',bestSettings, ...
        'baselineTerms',baselineTerms,'bestTerms',bestTerms,'history',tested, ...
        'testedParameters',tested,'testedCount',testedCount, ...
        'baselineBandBalanceError',baselineTerms.meanSpectrum, ...
        'baselineEnvelopeError',baselineTerms.temporalEnvelope, ...
        'shiftTimes',bestSimulation.options.referenceShiftTimes, ...
        'shiftTimesEstimated',true,'calibratedBounds',bounds, ...
        'sourcePath',string(sourcePath),'bandsHz',referenceFeatures.bandsHz, ...
        'sourceModelVerified',modelVerified,'sourceModelRefitted',modelRefitted, ...
        'sourceFitMetrics',fitMetrics(result),'fittedResult',result, ...
        'referenceFeatures',referenceFeatures,'bestFeatures',bestFeatures,'baselineFeatures',baselineFeatures, ...
        'baselineSections',engineCalibrationSections(referenceFeatures,baselineFeatures), ...
        'bestSections',engineCalibrationSections(referenceFeatures,bestFeatures), ...
        'simulationOptions',bestSimulation.options,'objectiveVersion','multires-v4-rpm-anchor','target','reconstruction', ...
        'sourceRPMMappingVersion','rpm-harmonics-v2', ...
        'note',"First interval [0,3.2] only. Shape, ridge, envelope, modulation and shift-flux errors use fixed audio time and RMS normalization. RPM and shifts are fitted proxies, not telemetry; no second-clip evaluation.");

    function evaluate(candidate,phase)
        values=zeros(1,numel(names));
        for index=1:numel(names)
            validateattributes(candidate.(names{index}),{'numeric'},{'scalar','real','finite'});
            values(index)=candidate.(names{index});
            if ~isfinite(values(index)) || values(index)<limits(index,1) || values(index)>limits(index,2)
                error('Calibration parameter %s lies outside its bounded search range.',names{index});
            end
        end
        if testedCount>0 && any(all(historyParameters(1:testedCount,:)==values,2)), return; end
        shifts=options.shiftTimes(:)'*candidate.shiftScale+candidate.shiftOffset;
        if any(diff(shifts)<.12) || shifts(1)<=.1 || shifts(end)>=duration-.02
            if ismember(phase,{'baseline','initial'})
                error('The %s shift offset/scale places shifts outside the first-clip interval.',phase);
            end
            return
        end
        trialOptions=simulationOptions; trialOptions.referenceShiftTimes=shifts;
        trial=simulateEngine('Challenger reference',trialOptions);
        [audio,fs]=renderEngineSimulation(result,trial,candidate);
        features=engineCalibrationFeatures(audio,fs,duration);
        [score,terms]=engineCalibrationScore(referenceFeatures,features);
        testedCount=testedCount+1;
        historyParameters(testedCount,:)=values;
        historyScores(testedCount)=score;
        historyTerms(testedCount,:)=cell2mat(struct2cell(terms))';
        historyPhase(testedCount)=string(phase);
        if score<bestScore
            bestScore=score; bestSettings=candidate; bestFeatures=features;
            bestTerms=terms; bestSimulation=trial; historyAccepted(testedCount)=true;
        end
        historyBestScores(testedCount)=bestScore;
        if isfield(options,'progressFcn') && ~isempty(options.progressFcn)
            options.progressFcn(testedCount,maxEvaluations,bestScore);
        end
    end
end

function settings=mergeSettings(settings,overrides)
    validateattributes(overrides,{'struct'},{'scalar'});
    fields=fieldnames(overrides);
    for k=1:numel(fields)
        if isfield(settings,fields{k}) && ~ismember(fields{k},{'sourceRPMTime','sourceRPMValues'})
            settings.(fields{k})=overrides.(fields{k});
        end
    end
    settings.component='all'; settings.includeAuxiliary=false; settings.spectralEvolution=1;
end
function verified = matchingProvenance(result,path,bounds,fs)
    verified = isstruct(result) && isscalar(result) && ...
        isfield(result,'sourcePath') && isfield(result,'sourceBounds') && ...
        isfield(result,'Fs') && isfield(result,'model');
    if ~verified, return; end
    candidateBounds = result.sourceBounds;
    verified = isnumeric(candidateBounds) && numel(candidateBounds)==2 && ...
        all(isfinite(candidateBounds)) && ...
        all(abs(candidateBounds(:)'-bounds)<=2/fs);
    if ~verified, return; end
    try
        modelPath=engineRecordingPath(result.sourcePath);
        verified=strcmpi(modelPath,path);
    catch
        verified=false;
    end
end

function metrics = fitMetrics(result)
    metrics = struct;
    for name = {'spectralSimilarity','fitSNRdB','bandMetrics'}
        if isfield(result,name{1}), metrics.(name{1}) = result.(name{1}); end
    end
end

