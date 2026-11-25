function result = reconstructTones(section,maxTones,floorDb,bandHz,curve,frameMs,options)
% Fit tracked chirps in frequency-dependent windows and synthesize residual texture.
% Options independently budget low/high orders, refine residual tones, fit
% within-window amplitude changes, and mix low/high residual texture.
    if nargin<6, frameMs=0; end
    if nargin<7, options=struct; end
    if isfield(options,'NoiseMix') && ~isfield(options,'HighNoiseMix')
        options.HighNoiseMix=options.NoiseMix;
    end
    defaults=struct('UseTracking',true,'UseChirps',true,'UseMultiband',true, ...
        'NoiseMix',0.25,'LowBandTones',maxTones,'HighBandTones',max(64,maxTones), ...
        'ResidualPasses',2,'BandSplitHz',1500,'HighNoiseMix',.6, ...
        'UseAmplitudeModulation',true);
    if isfield(options,'UseAmplitudeMod') && ~isfield(options,'UseAmplitudeModulation')
        options.UseAmplitudeModulation=options.UseAmplitudeMod;
    end
    names=fieldnames(defaults);
    for i=1:numel(names)
        if ~isfield(options,names{i}), options.(names{i})=defaults.(names{i}); end
    end
    x=section.audio(:); fs=section.Fs;
    validateattributes(x,{'numeric'},{'real','finite','nonempty'});
    validateattributes(fs,{'numeric'},{'scalar','positive','finite'});
    validateattributes(maxTones,{'numeric'},{'scalar','integer','positive','finite'});
    validateattributes(floorDb,{'numeric'},{'scalar','real','finite','<=',0});
    validateattributes(bandHz,{'numeric'},{'vector','numel',2,'nonnegative','real','finite','increasing'});
    validateattributes(curve,{'numeric'},{'2d','ncols',3,'finite','real'});
    validateattributes(frameMs,{'numeric'},{'scalar','real','finite','nonnegative'});
    validateattributes(options.NoiseMix,{'numeric'},{'scalar','real','finite','>=',0,'<=',1});
    validateattributes(options.HighNoiseMix,{'numeric'},{'scalar','real','finite','>=',0,'<=',1});
    validateattributes(options.LowBandTones,{'numeric'},{'scalar','integer','nonnegative','finite'});
    validateattributes(options.HighBandTones,{'numeric'},{'scalar','integer','nonnegative','finite'});
    validateattributes(options.ResidualPasses,{'numeric'},{'scalar','integer','>=',0,'<=',4,'finite'});
    validateattributes(options.BandSplitHz,{'numeric'},{'scalar','positive','finite','real'});
    validateattributes(options.UseAmplitudeModulation,{'logical','numeric'},{'scalar','binary'});
    if size(curve,1)<2 || curve(1,1)~=0 || any(diff(curve(:,1))<=0) || ...
            any(curve(:,2)<=0) || any(curve(:,3)<0)
        error("Curve times must increase from zero, pitches must be positive, and gains nonnegative.");
    end
    bandHz(2)=min(bandHz(2),fs/2);
    if bandHz(2)<=bandHz(1), error("Frequency band does not overlap the recording bandwidth."); end
    n=numel(x); frameLength=n;
    if frameMs>0, frameLength=min(n,round(fs*frameMs/1000)); end
    if frameLength<8, error("The analysis frame needs at least eight samples."); end
    bands=bandHz; lengths=frameLength; budgets=maxTones;
    % Longer low-band observations resolve closely spaced engine orders.
    if options.UseMultiband && ...
            bandHz(1)<options.BandSplitHz && bandHz(2)>options.BandSplitHz
        bands=[bandHz(1) options.BandSplitHz;options.BandSplitHz bandHz(2)];
        lengths=[min(n,2*frameLength),frameLength];
        % Give each resolution its full budget so the extra low-band detail
        % does not displace the high-frequency supercharger components.
        budgets=[options.LowBandTones,options.HighBandTones];
    elseif bandHz(2)<=options.BandSplitHz
        budgets=options.LowBandTones;
    elseif bandHz(1)>=options.BandSplitHz
        budgets=options.HighBandTones;
    end
    tonal=zeros(size(x)); allFrames=cell(1,size(bands,1));
    allStarts=cell(size(allFrames)); allTracks=cell(size(allFrames));
    diagnostics=cell(size(allFrames));
    nextId=1; modelTones=emptyTones();modelSourceTimes=zeros(0,1);
    for band=1:size(bands,1)
        [component,frames,starts,tracks,nextId,diagnostics{band}]=reconstructBand( ...
            x,fs,lengths(band),budgets(band),floorDb,bands(band,:),options,nextId);
        tonal=tonal+component;
        allFrames{band}=frames; allStarts{band}=starts; allTracks{band}=tracks;
        middle=max(1,round(numel(frames)/2));
        modelTones=[modelTones;frames{middle}]; %#ok<AGROW>
        center=(starts(middle)-1+(lengths(band)-1)/2)/fs;
        modelSourceTimes=[modelSourceTimes;repmat(center,height(frames{middle}),1)]; %#ok<AGROW>
    end
    % Existing UI uses the short-band grid. Return full band metadata too.
    starts=allStarts{end}; frameTones=cell(size(starts));
    for i=1:numel(starts)
        combined=emptyTones();
        for band=1:size(bands,1)
            centers=allStarts{band}-1+(lengths(band)-1)/2;
            [~,near]=min(abs(centers-(starts(i)-1+(frameLength-1)/2)));
            combined=[combined;allFrames{band}{near}]; %#ok<AGROW>
        end
        frameTones{i}=combined;
    end
    residual=x-tonal;
    [noise,mixedNoise,noiseFrequencies,noisePSD,noiseMixByFrequency]= ...
        synthesizeResidual(residual,fs,frameLength,bandHz,options);
    rebuilt=tonal+mixedNoise;
    result=struct('reference',x,'reconstruction',rebuilt,'tonal',tonal, ...
        'noise',noise,'mixedNoise',mixedNoise,'residual',residual,'Fs',fs,'optionsUsed',options);
    result.tones=modelTones(:,1:3);
    result.steady=renderSteady(result.tones,frameLength,fs);
    result.frameTones=frameTones; result.frameStartSeconds=(starts-1)/fs;
    result.frameDuration=frameLength/fs; result.analysisBands=bands;
    result.bandFrames=allFrames;
    result.bandFrameStartSeconds=cellfun(@(s)(s-1)/fs,allStarts,'UniformOutput',false);
    result.bandFrameDurations=lengths/fs;
    result.fitDiagnostics=vertcat(diagnostics{:});
    result.tracks=vertcat(allTracks{:});
    result.harmonicFamilies=findFamilies(result.tracks);
    result.model=struct('tones',result.tones,'noiseFrequencies',noiseFrequencies, ...
        'noisePSD',noisePSD,'referenceRMS',rms(x),'noiseRMS',rms(residual), ...
        'noiseMix',1,'noiseMixByFrequency',noiseMixByFrequency, ...
        'mixedNoiseRMS',rms(mixedNoise),'toneSourceTimes',modelSourceTimes);
    result.fitSNRdB=20*log10(max(norm(x),realmin)/max(norm(x-rebuilt),realmin));
    w=hann(min(2048,n),'periodic');
    a=abs(spectrogram(x,w,floor(numel(w)/2),[],fs));
    b=abs(spectrogram(rebuilt,w,floor(numel(w)/2),[],fs));
    result.spectralSimilarity=dot(a(:),b(:))/max(norm(a(:))*norm(b(:)),realmin);
    t=(0:round(curve(end,1)*fs)-1)'/fs;
    pitch=interp1(curve(:,1),curve(:,2),t); gain=interp1(curve(:,1),curve(:,3),t);
    cycles=cumtrapz(t,pitch); y=zeros(size(t));
    for i=1:height(result.tones)
        frequency=result.tones.Hz(i);
        guard=min(1,max(0,(fs/2-frequency*pitch)/(.025*fs)));
        y=y+result.tones.Amplitude(i)*guard.*cos(2*pi*frequency*cycles+result.tones.PhaseRad(i));
    end
    result.sweep=gain.*y;
    result.sweepCurve=curve;
end

function [rebuilt,frames,starts,tracks,nextId,diagnostics]=reconstructBand(x,fs,n,budget,floorDb,band,options,nextId)
    hop=max(1,floor(n/4));
    starts=unique([1:hop:numel(x)-n+1,numel(x)-n+1]);
    count=numel(starts); frequencies=cell(size(starts));
    floors=zeros(size(starts));
    initialBudget=min([budget,128,max(1,floor(n/4))]);
    extraBudget=min(12,ceil(initialBudget/4));
    maximumTones=min([128,max(1,floor(n/4)),initialBudget+options.ResidualPasses*extraBudget]);
    for i=1:count
        [frequencies{i},floors(i)]=detectPeaks( ...
            x(starts(i)+(0:n-1)),fs,initialBudget,floorDb,band);
    end
    centeredTime=((0:n-1)'-(n-1)/2)/fs;
    fits=cell(size(starts)); parameters=cell(size(starts));
    passErrors=zeros(count,options.ResidualPasses+1);
    passCounts=zeros(size(passErrors));
    firstId=nextId;
    for pass=0:options.ResidualPasses
        previousFrequencies=frequencies;
        if pass>0
            addedAny=false;
            for i=1:count
                source=x(starts(i)+(0:n-1));
                candidates=detectPeaks(source-fits{i},fs,extraBudget*3,floorDb,band,floors(i));
                room=min(extraBudget,maximumTones-numel(frequencies{i}));
                added=0;
                for candidate=candidates'
                    % A residual sidelobe of an existing order is not a new
                    % order. Keep candidates separated by physical resolution.
                    if added>=room, break; end
                    if isempty(frequencies{i}) || all(abs(candidate-frequencies{i})>1.5*fs/n)
                        frequencies{i}(end+1,1)=candidate;
                        added=added+1;
                        addedAny=true;
                    end
                end
            end
            if ~addedAny
                passErrors(:,pass+1:end)=repmat(passErrors(:,pass),1,options.ResidualPasses-pass+1);
                passCounts(:,pass+1:end)=repmat(passCounts(:,pass),1,options.ResidualPasses-pass+1);
                break
            end
        end
        proposedFrequencies=frequencies;
        [ids,~]=trackFrequencies(frequencies,firstId,options.UseTracking);
        for i=1:count
            frequency=proposedFrequencies{i}; chirp=zeros(size(frequency));
            if options.UseChirps && options.UseTracking
                for tone=1:numel(frequency)
                    times=[]; pitches=[];
                    for neighbor=max(1,i-1):min(count,i+1)
                        match=find(ids{neighbor}==ids{i}(tone),1);
                        if ~isempty(match)
                            times(end+1)=(starts(neighbor)-starts(i))/fs; %#ok<AGROW>
                            pitches(end+1)=proposedFrequencies{neighbor}(match); %#ok<AGROW>
                        end
                    end
                    if numel(times)>1
                        line=polyfit(times,pitches,1); chirp(tone)=line(1);
                    end
                end
            end
            chirp=max(-4000,min(4000,chirp));
            source=x(starts(i)+(0:n-1));
            [frame,amplitude,phase,chirp,slope]=fitOrders( ...
                source,centeredTime,frequency,chirp,options.UseAmplitudeModulation);
            errorNorm=norm(source-frame);
            if pass>0 && errorNorm>norm(source-fits{i})*(1+1e-10)
                % Changing neighbors can perturb a chirp estimate. Retain an
                % already better fit rather than making a residual pass worse.
                frequencies{i}=previousFrequencies{i};
            else
                fits{i}=frame;
                parameters{i}=struct('amplitude',amplitude,'phase',phase, ...
                    'chirp',chirp,'slope',slope);
            end
            passErrors(i,pass+1)=rms(source-fits{i});
            passCounts(i,pass+1)=numel(frequencies{i});
        end
    end
    % Re-link after any rejected additions; stored fit parameters do not change.
    [ids,nextId]=trackFrequencies(frequencies,firstId,options.UseTracking);
    rebuilt=zeros(size(x)); weights=zeros(size(x)); frames=cell(size(starts));
    taper=hann(n+2); taper=taper(2:end-1);
    tracks=table('Size',[0 6],'VariableTypes',repmat({'double'},1,6), ...
        'VariableNames',{'TrackId','Time','Hz','Amplitude','ChirpHzPerSec','AmplitudeSlope'});
    half=(n-1)/(2*fs);
    for i=1:count
        frequency=frequencies{i}; p=parameters{i}; k=numel(frequency);
        % Amplitude is at the center; PhaseRad is at the start, preserving the
        % legacy first three columns while adding a scalar AM slope (units/s).
        phaseStart=p.phase-2*pi*frequency*half+pi*p.chirp*half^2;
        frames{i}=table(frequency,p.amplitude,phaseStart,p.chirp,ids{i},p.slope, ...
            'VariableNames',{'Hz','Amplitude','PhaseRad','ChirpHzPerSec','TrackId','AmplitudeSlope'});
        indices=starts(i)+(0:n-1);
        rebuilt(indices)=rebuilt(indices)+fits{i}.*taper;
        weights(indices)=weights(indices)+taper;
        time=repmat((starts(i)-1+(n-1)/2)/fs,k,1);
        tracks=[tracks;table(ids{i},time,frequency,p.amplitude,p.chirp,p.slope, ...
            'VariableNames',tracks.Properties.VariableNames)]; %#ok<AGROW>
    end
    rebuilt=rebuilt./weights;
    diagnostics=struct('bandHz',band,'initialBudget',initialBudget, ...
        'additionalTonesPerPass',extraBudget,'maximumTones',maximumTones, ...
        'residualPasses',options.ResidualPasses,'frameSamples',n, ...
        'frameResidualRMSByPass',passErrors,'frameToneCountsByPass',passCounts, ...
        'meanResidualRMSByPass',mean(passErrors,1));
end

function [ids,nextId]=trackFrequencies(frequencies,nextId,useTracking)
    ids=cell(size(frequencies));
    for i=1:numel(frequencies)
        current=frequencies{i}; ids{i}=zeros(size(current));
        if i>1 && useTracking
            previous=frequencies{i-1}; used=false(size(previous));
            for tone=1:numel(current)
                distance=abs(previous-current(tone)); distance(used)=Inf;
                [nearest,match]=min(distance);
                if ~isempty(nearest) && nearest<max(35,.025*current(tone))
                    ids{i}(tone)=ids{i-1}(match); used(match)=true;
                end
            end
        end
        for tone=1:numel(current)
            if ids{i}(tone)==0
                ids{i}(tone)=nextId; nextId=nextId+1;
            end
        end
    end
end

function [frame,amplitude,phase,chirp,slope]=fitOrders(source,time,frequency,chirp,useAM)
    k=numel(frequency);
    if k==0
        frame=zeros(size(source)); amplitude=zeros(0,1); phase=amplitude;
        slope=amplitude; return
    end
    angles=2*pi*(time*frequency'+.5*time.^2*chirp');
    basis=[cos(angles),sin(angles)]; coefficients=basis\source;
    frame=basis*coefficients;
    if any(chirp)
        fixedAngles=2*pi*time*frequency';
        fixedBasis=[cos(fixedAngles),sin(fixedAngles)];
        fixedCoefficients=fixedBasis\source;
        fixedFrame=fixedBasis*fixedCoefficients;
        if norm(source-fixedFrame)<norm(source-frame)
            chirp(:)=0; angles=fixedAngles;
            coefficients=fixedCoefficients; frame=fixedFrame;
        end
    end
    amplitude=hypot(coefficients(1:k),coefficients(k+1:end));
    phase=atan2(-coefficients(k+1:end),coefficients(1:k));
    slope=zeros(k,1);
    if useAM
        % Constrain each amplitude slope to its fitted phase direction. This
        % is true scalar AM, so a stored amplitude+slope reproduces the fit
        % exactly; there is no discarded quadrature-slope component.
        half=max(max(abs(time)),eps);
        carriers=cos(angles+phase');
        basis=[carriers,carriers.*(time/half)];
        linear=basis\source;
        center=linear(1:k); change=linear(k+1:end);
        negative=center<0;
        phase(negative)=phase(negative)+pi;
        center(negative)=-center(negative); change(negative)=-change(negative);
        change=max(-center,min(center,change));
        variableFrame=sum((center'+(time/half)*change').*cos(angles+phase'),2);
        if norm(source-variableFrame)<=norm(source-frame)
            frame=variableFrame; amplitude=center; slope=change/half;
        else
            % Restore the constant fit's phase if the positivity constraint
            % made the proposed envelope less accurate.
            phase=atan2(-coefficients(k+1:end),coefficients(1:k));
        end
    end
end
function [frequency,referenceLevel]=detectPeaks(x,fs,maxTones,floorDb,band,referenceLevel)
    n=numel(x); nfft=2^nextpow2(4*n);
    [power,f]=periodogram(x-mean(x),blackmanharris(n),nfft,fs,'power');
    level=pow2db(max(power,realmin)); inBand=f>=band(1)&f<band(2)&f>0;
    if nargin<6, referenceLevel=max(level(inBand)); end
    if isempty(referenceLevel), referenceLevel=-Inf; end
    if ~any(inBand) || max(abs(x))<1e-12 || maxTones==0
        frequency=zeros(0,1); return
    end
    [height,indices]=findpeaks(level,'MinPeakDistance',max(1,round(3*nfft/n)));
    denominator=2*(level(indices-1)-2*level(indices)+level(indices+1));
    denominator(abs(denominator)<eps)=-eps;
    delta=(level(indices-1)-level(indices+1))./denominator;
    frequency=f(indices)+(fs/nfft)*max(-.5,min(.5,delta));
    % Roundoff near an exact shared band edge must choose the same band for
    % both window lengths. One millihertz is far below either resolution.
    for edge=band
        near=abs(frequency-edge)<.001;
        frequency(near)=edge;
    end
    % Gate refined frequencies, not FFT-bin centers: different window sizes
    % can put one boundary order on opposite sides of the split's bin grid.
    % Gate before the quota so an excluded neighbor does not consume a slot.
    keep=frequency>=band(1)&frequency<band(2)&frequency>0& ...
        height>=referenceLevel+floorDb;
    frequency=frequency(keep); height=height(keep);
    [~,order]=sort(height,'descend');
    frequency=frequency(order(1:min(maxTones,end)));
end

function tones=emptyTones()
    tones=table('Size',[0 6],'VariableTypes',repmat({'double'},1,6), ...
        'VariableNames',{'Hz','Amplitude','PhaseRad','ChirpHzPerSec','TrackId','AmplitudeSlope'});
end

function y=renderSteady(tones,n,fs)
    time=(0:n-1)'/fs; y=zeros(n,1);
    for i=1:height(tones)
        y=y+tones.Amplitude(i)*cos(2*pi*tones.Hz(i)*time+tones.PhaseRad(i));
    end
end

function [noise,mixedNoise,f,psd,mix]=synthesizeResidual(residual,fs,frameLength,band,options)
    % Model time-varying residual spectra with new random phases. Retain no
    % source samples. A private stream leaves MATLAB's global RNG untouched.
    n=min(numel(residual),max(256,frameLength)); hop=max(1,floor(n/2));
    starts=unique([1:hop:numel(residual)-n+1,numel(residual)-n+1]);
    noise=zeros(size(residual)); mixedNoise=zeros(size(residual)); weights=zeros(size(residual));
    window=hann(n+2); window=window(2:end-1);
    stream=RandStream('mt19937ar','Seed',417);
    fFull=(0:n-1)'*fs/n;
    mixFull=residualGain(min(fFull,fs-fFull),options);
    inBand=(fFull>=band(1)&fFull<=band(2))|(fs-fFull>=band(1)&fs-fFull<=band(2));
    for first=starts
        indices=first+(0:n-1); source=residual(indices);
        envelope=sqrt(movmean(abs(fft(source.*window)).^2,max(3,2*floor(n*.003/2)+1)));
        white=fft(randn(stream,n,1));
        shaped=real(ifft(white.*envelope.*inBand));
        sourceInBand=real(ifft(fft(source).*inBand));
        shaped=shaped*(rms(sourceInBand)/max(rms(shaped),realmin));
        mixed=real(ifft(fft(shaped).*mixFull));
        noise(indices)=noise(indices)+window.*shaped; weights(indices)=weights(indices)+window;
        mixedNoise(indices)=mixedNoise(indices)+window.*mixed;
    end
    [psd,f]=pwelch(residual,hann(n,'periodic'),floor(n/2),max(2048,2^nextpow2(n)),fs);
    psd=movmean(psd,9); psd(f<band(1)|f>band(2))=0;
    mix=residualGain(f,options);
    noise=noise./weights;
    noise=noise*(sqrt(trapz(f,psd))/max(rms(noise),realmin));
    mixedNoise=mixedNoise./weights;
    % Normalize to the MIXED target power, never to the raw residual power:
    % doing the latter would undo frequency-dependent noise attenuation.
    targetPower=trapz(f,psd.*mix.^2);
    mixedNoise=mixedNoise*(sqrt(targetPower)/max(rms(mixedNoise),realmin));
end

function gain=residualGain(f,options)
    % Smoothly cross between low/high noise controls over 1/3 of the split
    % frequency, avoiding a sharp artificial seam in regenerated texture.
    width=max(50,options.BandSplitHz/3);
    u=min(1,max(0,(f-options.BandSplitHz+width/2)/width));
    blend=u.^2.*(3-2*u);
    gain=options.NoiseMix+(options.HighNoiseMix-options.NoiseMix)*blend;
end

function families=findFamilies(tracks)
    % Candidate harmonic relationships are descriptive, not source labels.
    families=table('Size',[0 5],'VariableTypes',repmat({'double'},1,5), ...
        'VariableNames',{'FamilyId','TrackId','Order','BaseHz','RelativeError'});
    if isempty(tracks), return; end
    uniqueIds=unique(tracks.TrackId); frequencies=zeros(size(uniqueIds));
    for i=1:numel(uniqueIds), frequencies(i)=median(tracks.Hz(tracks.TrackId==uniqueIds(i))); end
    [frequencies,orderByFrequency]=sort(frequencies); uniqueIds=uniqueIds(orderByFrequency);
    assigned=false(size(frequencies)); familyId=0;
    for base=1:numel(frequencies)
        if assigned(base), continue; end
        order=round(frequencies/frequencies(base));
        difference=abs(frequencies-order*frequencies(base))./max(frequencies,eps);
        members=find(~assigned&order>=1&order<=16&difference<.015);
        % Repeated detections of one order do not establish a harmonic family.
        if numel(unique(order(members)))<3, continue; end
        familyId=familyId+1;
        for member=members'
            families=[families;{familyId,uniqueIds(member),order(member),frequencies(base),difference(member)}]; %#ok<AGROW>
        end
        assigned(members)=true;
    end
end
