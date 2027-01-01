function result = candidateComponents(result,engineMaxHz,whineMinHz,options)
%CANDIDATECOMPONENTS Group fitted orders using editable frequency heuristics.
% These are audition candidates, not measured physical source separation.
% Engine tracks remain wholly within the engine region. Whine candidates may
% briefly dip below the whine floor, but never enter the engine region.
% Middle, overlapping, engine-crossing, or unsupported high tracks remain
% unassigned. Supported families can claim a bounded share of nearby residual
% texture when its envelope follows the family. Independent texture remains
% unassigned. The original analysis and fitted sound are kept.
%
% components.engine/whine/unassigned are sample-aligned column vectors whose
% sum equals reconstruction to floating-point precision. componentLabels and
% model.toneGroups align with model.tones; componentModels holds solo models.
% options.TrackCoverage (default .8, range .5..1) is the required fraction of
% a whine track's fitted windows wholly above whineMinHz. Its median center
% frequency must also exceed that floor; its minimum must exceed engineMaxHz.
if nargin<2, engineMaxHz = 1500; end
if nargin<3, whineMinHz = 2000; end
if nargin<4 || isempty(options), options = struct; end
if ~isfield(options,'TrackCoverage'), options.TrackCoverage = .8; end
if ~isfield(options,'TrackConfidence'), options.TrackConfidence = .6; end
if ~isfield(options,'ResidualWhineMax'), options.ResidualWhineMax = .3; end
validateattributes(engineMaxHz,{'numeric'},{'scalar','real','finite','nonnegative'});
validateattributes(whineMinHz,{'numeric'},{'scalar','real','finite','nonnegative'});
validateattributes(options.TrackCoverage,{'numeric'}, ...
    {'scalar','real','finite','>=',.5,'<=',1});
validateattributes(options.TrackConfidence,{'numeric'},{'scalar','real','finite','>=',0,'<=',1});
validateattributes(options.ResidualWhineMax,{'numeric'},{'scalar','real','finite','>=',0,'<=',1});
fs = result.Fs;
n = numel(result.reconstruction);
names = ["engine","whine","unassigned"];
components = zeros(n,3);
ids = zeros(0,1);
lows = zeros(0,1);
highs = zeros(0,1);
centers = zeros(0,1);
observationTime = zeros(0,1);
observationAmplitude = zeros(0,1);
hasBands = isfield(result,'bandFrames') && ...
    isfield(result,'bandFrameStartSeconds') && isfield(result,'bandFrameDurations');
% Preserve whole-track identity across time. Include chirp excursions within
% each fitted window, rather than classifying only its central frequency.
if hasBands
    for band = 1:numel(result.bandFrames)
        frames = result.bandFrames{band};
        count = round(result.bandFrameDurations(band)*fs);
        half = (count-1)/(2*fs);
        for frame = 1:numel(frames)
            tones = frames{frame};
            if ismember('TrackId',tones.Properties.VariableNames)
                chirp = chirps(tones);
                ids = [ids;tones.TrackId]; %#ok<AGROW>
                lows = [lows;tones.Hz-abs(chirp)*half]; %#ok<AGROW>
                highs = [highs;tones.Hz+abs(chirp)*half]; %#ok<AGROW>
                centers = [centers;tones.Hz]; %#ok<AGROW>
                observationTime = [observationTime;repmat( ...
                    result.bandFrameStartSeconds{band}(frame)+half,height(tones),1)]; %#ok<AGROW>
                observationAmplitude = [observationAmplitude;abs(tones.Amplitude)]; %#ok<AGROW>
            end
        end
    end
end
if isempty(ids)
    trackIds = zeros(0,1);
    trackLabels = strings(0,1);
    minimum = zeros(0,1);
    maximum = zeros(0,1);
    medianHz = zeros(0,1);
    whineCoverage = zeros(0,1);
else
    [trackIds,~,index] = unique(ids);
    minimum = accumarray(index,lows,[],@min);
    maximum = accumarray(index,highs,[],@max);
    medianHz = accumarray(index,centers,[],@median);
    whineCoverage = accumarray(index,double(lows>=whineMinHz),[],@mean);
    trackLabels = classify(minimum,maximum,engineMaxHz,whineMinHz);
    % A brief dip into the gap need not discard an otherwise persistent
    % high-frequency candidate. Any excursion into the engine range remains
    % uncertain, regardless of the median or the coverage setting.
    whine = whineCoverage>=options.TrackCoverage & ...
        medianHz>=whineMinHz & minimum>engineMaxHz;
    trackLabels(whine) = "unassigned";
end
[evidence,trajectories] = candidateWhineEvidence(trackIds,ids,observationTime, ...
    centers,observationAmplitude,engineMaxHz,whineMinHz);
eligible = whineCoverage>=options.TrackCoverage & medianHz>=whineMinHz & minimum>engineMaxHz;
% Compare fitted ridges to natural-aspiration controls. Frequency proximity
% alone cannot promote noise, and the engine candidate remains untouched.
evidence.ControlContrastDB=zeros(size(trackIds));
if ~isempty(ids) && isfield(result,'reference')
    [db,floorDB]=engineToneContrast(result.reference,fs,observationTime,centers);
    energy=observationAmplitude.^2;
    relative=accumarray(index,energy.*(db-floorDB))./max(accumarray(index,energy),eps);
    evidence.ControlContrastDB=relative;
    adjustment=max(-.075,min(.065,.025*relative));
    adjustment(~eligible | evidence.FamilyEvidence<.45)=0;
    evidence.WhineConfidence=min(1,max(0,evidence.WhineConfidence+adjustment));
end
convincing = eligible & evidence.WhineConfidence>=options.TrackConfidence;
trackLabels(convincing) = "whine";
result.componentTrackSummary = table(trackIds,minimum,medianHz,maximum, ...
    whineCoverage,trackLabels,'VariableNames', ...
    {'TrackId','MinimumHz','MedianHz','MaximumHz','WhineCoverage','CandidateGroup'});
result.componentTrackSummary = [result.componentTrackSummary evidence];
centralLabels = strings(0,1);
centralHz = zeros(0,1);
promotedFrames = recoverHalfCompanionObservations(result,hasBands,trackIds,trackLabels,engineMaxHz,whineMinHz,fs);
if hasBands
    for band = 1:numel(result.bandFrames)
        frames = result.bandFrames{band};
        count = round(result.bandFrameDurations(band)*fs);
        half = (count-1)/(2*fs);
        time = (0:count-1)'/fs;
        taper = hann(count+2);
        taper = taper(2:end-1);
        weighted = zeros(n,3);
        weights = zeros(n,1);
        for frame = 1:numel(frames)
            tones = frames{frame};
            groups = labelsFor(tones,half,trackIds,trackLabels,engineMaxHz,whineMinHz);
            if ~isempty(promotedFrames) && any(promotedFrames{band}{frame})
                groups(promotedFrames{band}{frame}) = "whine";
            end
            tones.CandidateGroup = groups;
            frames{frame} = tones;
            start = round(result.bandFrameStartSeconds{band}(frame)*fs)+1;
            indices = start+(0:count-1);
            chirp = chirps(tones);
            block = zeros(count,3);
            for tone = 1:height(tones)
                % Stored Hz is the center frequency; stored PhaseRad is at
                % the window start. Convert Hz to its start value first.
                phase = tones.PhaseRad(tone)+2*pi*( ...
                    (tones.Hz(tone)-chirp(tone)*half)*time+ ...
                    .5*chirp(tone)*time.^2);
                group = find(names==groups(tone),1);
                amplitude=tones.Amplitude(tone)*ones(size(time));
                if ismember('AmplitudeSlope',tones.Properties.VariableNames)
                    amplitude=amplitude+tones.AmplitudeSlope(tone)*(time-half);
                end
                block(:,group) = block(:,group)+amplitude.*cos(phase);
            end
            weighted(indices,:) = weighted(indices,:)+block.*taper;
            weights(indices) = weights(indices)+taper;
        end
        % Reproduce reconstructTones' independent overlap-add per band.
        active = weights>0;
        components(active,:) = components(active,:)+weighted(active,:)./weights(active);
        result.bandFrames{band} = frames;
        middle = frames{max(1,round(numel(frames)/2))};
        centralLabels = [centralLabels;middle.CandidateGroup]; %#ok<AGROW>
        centralHz = [centralHz;middle.Hz]; %#ok<AGROW>
    end
end
promotedKeys = promotedKeysFromFrames(result,promotedFrames,fs);
if isfield(result,'frameTones')
    half = max(0,(round(result.frameDuration*fs)-1)/(2*fs));
    for frame = 1:numel(result.frameTones)
        tones = result.frameTones{frame};
        tones.CandidateGroup = labelsFor(tones,half,trackIds,trackLabels, ...
            engineMaxHz,whineMinHz);
        if ~isempty(promotedKeys) && ~isempty(tones)
            frameCenter = result.bandFrameStartSeconds{end}(frame)+half;
            tones.CandidateGroup = applyPromotedKeys(tones.CandidateGroup, ...
                repmat(frameCenter,height(tones),1),tones.Hz,promotedKeys);
        end
        result.frameTones{frame} = tones;
    end
end
if isfield(result,'tracks')
    tones = result.tracks;
    tones.CandidateGroup = labelsFor(tones,0,trackIds,trackLabels,engineMaxHz,whineMinHz);
    if ~isempty(promotedKeys) && ~isempty(tones)
        tones.CandidateGroup = applyPromotedKeys(tones.CandidateGroup, ...
            tones.Time,tones.Hz,promotedKeys);
    end
    result.tracks = tones;
end
if ~isfield(result,'model'), result.model = struct('tones',result.tones); end
modelTones = result.model.tones;
if height(modelTones)==numel(centralLabels) && ...
        all(abs(modelTones.Hz-centralHz)<1e-8)
    labels = centralLabels;
else
    labels = labelsFor(modelTones,0,trackIds,trackLabels,engineMaxHz,whineMinHz);
end
result.componentLabels = labels;
result.model.toneGroups = labels;
result.candidateGuides = [engineMaxHz whineMinHz];
% Put all regenerated residual texture and floating-point render closure in
% unassigned. This guarantees the candidates reconstruct the existing mix.
residual = result.reconstruction(:)-sum(components,2);
% Only actual regenerated texture is eligible; render closure stays uncertain.
if isfield(result,'mixedNoise'), residual = result.mixedNoise(:); end
[residualWhine,residualWeights] = candidateWhineResidual(residual,fs, ...
    trajectories,convincing,evidence.WhineConfidence,options.ResidualWhineMax,result.model);
components(:,2) = components(:,2)+residualWhine;
components(:,3) = result.reconstruction(:)-(components(:,1)+components(:,2));
result.model.residualWhineWeights = residualWeights;
result.components = struct;
result.componentModels = struct;
for group = 1:numel(names)
    name = names(group);
    result.components.(name) = components(:,group);
    model = result.model;
    model.tones = modelTones(labels==name,:);
    model.toneGroups = labels(labels==name);
    if name=="engine"
        if isfield(model,'noisePSD'), model.noisePSD = zeros(size(model.noisePSD)); end
        if isfield(model,'noiseMix'), model.noiseMix = 0; end
        if isfield(model,'noiseMixByFrequency')
            model.noiseMixByFrequency=zeros(size(model.noiseMixByFrequency));
        end
        if isfield(model,'noiseRMS'), model.noiseRMS = 0; end
    elseif isfield(model,'noisePSD')
        % Shared deterministic residual phases in the simulation renderer use
        % these amplitude weights; squared PSD weights describe solo models.
        amplitudeWeight = residualWeights;
        if name=="unassigned", amplitudeWeight = 1-amplitudeWeight; end
        model.noisePSD = model.noisePSD.*amplitudeWeight.^2;
        model.residualWhineWeights = zeros(size(residualWeights));
    end
    model.referenceRMS = sqrt(mean(components(:,group).^2));
    result.componentModels.(name) = model;
end
result.componentGrouping = struct('engineMaxHz',engineMaxHz,'whineMinHz',whineMinHz, ...
    'trackCoverage',options.TrackCoverage, ...
    'trackConfidence',options.TrackConfidence,'residualWhineMax',options.ResidualWhineMax, ...
    'method',"Frequency guides with harmonic-family, motion, and drop evidence", ...
    'note',"Frequency heuristics only; engine and whine spectra can overlap. " + ...
        "Candidate labels do not establish a physical source. Whine candidates " + ...
        "may briefly cross the whine floor, but never the engine ceiling. " + ...
        "Unassigned includes uncertain or engine-crossing tracks and independent residual texture.");
maximumConfidence = 0;
if ~isempty(evidence), maximumConfidence = max(evidence.WhineConfidence); end
result.componentEvidence = struct('hasConvincingWhine',any(convincing), ...
    'maxConfidence',maximumConfidence,'familyCounts',sum(convincing & evidence.FamilyEvidence>0), ...
    'residualFraction',sum(residualWhine.^2)/max(sum(residual.^2),realmin), ...
    'note',"Candidate evidence only: co-moving or sustained harmonic families support whine; " + ...
    "engine-explained orders and unrelated texture remain uncertain. No convincing family is a valid result.");
end

function labels = labelsFor(tones,half,ids,groups,engineMaxHz,whineMinHz)
chirp = chirps(tones);
labels = classify(tones.Hz-abs(chirp)*half,tones.Hz+abs(chirp)*half, ...
    engineMaxHz,whineMinHz);
if ismember('TrackId',tones.Properties.VariableNames) && ~isempty(ids)
    [found,index] = ismember(tones.TrackId,ids);
    labels(found) = groups(index(found));
end
end

function values = chirps(tones)
values = zeros(height(tones),1);
if ismember('ChirpHzPerSec',tones.Properties.VariableNames)
    values = tones.ChirpHzPerSec;
end
end

function labels = classify(minimum,maximum,engineMaxHz,whineMinHz)
labels = repmat("unassigned",size(minimum));
% If editable thresholds overlap, their shared region remains uncertain.
engine = maximum<=engineMaxHz & maximum<whineMinHz;
labels(engine) = "engine";
end

function promoted = recoverHalfCompanionObservations(result,hasBands,trackIds,trackLabels,engineMaxHz,whineMinHz,fs)
% Promote unassigned 0.5x observations paired with accepted 2.2-3.2 kHz
% whine triads while leaving engine-band observations untouched.
promoted = {};
if ~hasBands || numel(result.bandFrames)<2 || ~isfield(result,'reference') || isempty(result.reference)
    return;
end
hiFrames = result.bandFrames{end};
hiHalf = (round(result.bandFrameDurations(end)*fs)-1)/(2*fs);
hiCenters = result.bandFrameStartSeconds{end}(:)+hiHalf;
hasTriad = false(numel(hiCenters),1);
whine1x = cell(numel(hiCenters),1);
for i = 1:numel(hiFrames)
    tones = hiFrames{i};
    if isempty(tones), continue; end
    groups = labelsFor(tones,hiHalf,trackIds,trackLabels,engineMaxHz,whineMinHz);
    w = tones.Hz(groups=="whine" & tones.Hz>=2200 & tones.Hz<=3200);
    if isempty(w), continue; end
    good = zeros(0,1);
    for k = 1:numel(w)
        f1 = w(k);
        if any(abs(tones.Hz-1.5*f1)./(1.5*f1)<=0.01) || any(abs(tones.Hz-2*f1)./(2*f1)<=0.01)
            good(end+1,1) = f1; %#ok<AGROW>
        end
    end
    if ~isempty(good)
        hasTriad(i) = true;
        whine1x{i} = good;
    end
end
if ~any(hasTriad), return; end
promoted = cell(1,numel(result.bandFrames));
for b = 1:numel(result.bandFrames)
    frames = result.bandFrames{b};
    half = (round(result.bandFrameDurations(b)*fs)-1)/(2*fs);
    centers = result.bandFrameStartSeconds{b}(:)+half;
    matched = cell(numel(frames),1);
    matchedTimes = zeros(0,1);
    for i = 1:numel(frames)
        tones = frames{i};
        m = false(height(tones),1);
        if ~isempty(tones)
            [~,hiIdx] = min(abs(hiCenters-centers(i)));
            if abs(hiCenters(hiIdx)-centers(i))<=0.05 && hasTriad(hiIdx)
                groups = labelsFor(tones,half,trackIds,trackLabels,engineMaxHz,whineMinHz);
                wList = whine1x{hiIdx};
                for r = 1:height(tones)
                    if groups(r)~="unassigned", continue; end
                    if any(abs(tones.Hz(r)-0.5*wList)./(0.5*wList)<=0.01)
                        m(r) = true;
                    end
                end
            end
        end
        matched{i} = m;
        if any(m), matchedTimes(end+1,1) = centers(i); end %#ok<AGROW>
    end
    promoted{b} = cell(numel(frames),1);
    for i = 1:numel(frames)
        tones = frames{i};
        m = matched{i};
        p = false(size(m));
        if any(m)
            nearby = matchedTimes(abs(matchedTimes-centers(i))<=0.12);
            if ~isempty(nearby) && (max(nearby)-min(nearby))>=0.10
                [dbObs,flrObs] = engineToneContrast(result.reference,fs, ...
                    repmat(centers(i),nnz(m),1),tones.Hz(m));
                p(m) = (dbObs-flrObs)>0;
            end
        end
        promoted{b}{i} = p;
    end
end
end

function keys = promotedKeysFromFrames(result,promotedFrames,fs)
keys = zeros(0,2);
for b = 1:numel(promotedFrames)
    half = (round(result.bandFrameDurations(b)*fs)-1)/(2*fs);
    for f = 1:numel(promotedFrames{b})
        mask = promotedFrames{b}{f};
        if any(mask)
            t = result.bandFrameStartSeconds{b}(f)+half;
            keys = [keys; repmat(t,nnz(mask),1), result.bandFrames{b}{f}.Hz(mask)]; %#ok<AGROW>
        end
    end
end
end

function groups = applyPromotedKeys(groups,times,hz,keys)
for k = 1:size(keys,1)
    hit = groups=="unassigned" & abs(times-keys(k,1))<1e-4 & abs(hz-keys(k,2))<1e-6;
    groups(hit) = "whine";
end
end
