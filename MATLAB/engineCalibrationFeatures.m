function features = engineCalibrationFeatures(audio,fs,duration)
%ENGINECALIBRATIONFEATURES Fixed-clock, RMS-independent first-clip features.
    audio=mean(audio,2);
    validateattributes(audio,{'numeric'},{'column','real','finite','nonempty'});
    count=min(numel(audio),round(duration*fs)); audio=audio(1:count);
    audio=audio/max(sqrt(mean(audio.^2)),1e-12);
    targetFs=32000;
    if fs~=targetFs, audio=resample(audio,targetFs,fs); end
    fs=targetFs;
    time=linspace(.02,duration-.02,96);
    edges=logspace(log10(35),log10(15800),49);
    bands=[35 150;150 400;400 900;900 1500;1500 2500;2500 4000;4000 6000;6000 9000;9000 12000;12000 15800];
    shape=zeros(48,numel(time),3); envelopes=zeros(size(bands,1),numel(time),3);
    ridge=zeros(5,numel(time));
    ridgeBands=[50 350;350 1500;1500 4000;4000 7900;7900 15800];
    windows=[.024 .064 .128];
    for resolution=1:3
        width=round(windows(resolution)*fs);
        [~,frequency,clock,power]=spectrogram(audio,hann(width,'periodic'), ...
            round(.75*width),2^nextpow2(width),fs);
        spacing=frequency(2)-frequency(1);
        pooled=zeros(48,numel(clock));
        for k=1:48
            selected=frequency>=edges(k) & frequency<edges(k+1);
            pooled(k,:)=sum(power(selected,:),1)*spacing;
        end
        relative=10*log10(max(pooled,1e-12)./max(sum(pooled,1),1e-12));
        shape(:,:,resolution)=interp1(clock,max(-65,relative)',time,'linear','extrap')';
        for k=1:size(bands,1)
            selected=frequency>=bands(k,1) & frequency<bands(k,2);
            envelope=10*log10(max(sum(power(selected,:),1)*spacing,1e-10));
            envelopes(k,:,resolution)=interp1(clock,envelope,time,'linear','extrap');
        end
        if resolution==3
            for k=1:size(ridgeBands,1)
                selected=frequency>=ridgeBands(k,1) & frequency<ridgeBands(k,2);
                section=power(selected,:); frequencies=frequency(selected);
                weights=max(section-.25*max(section,[],1),0).^2;
                center=sum(weights.*log2(frequencies),1)./max(sum(weights,1),eps);
                ridge(k,:)=interp1(clock,center,time,'linear','extrap');
            end
        end
    end
    envelope=mean(envelopes,3);
    centered=envelope-mean(envelope,2);
    modulation=abs(fft(centered,[],2))/numel(time);
    flux=[zeros(size(bands,1),1) diff(envelope,1,2)];
    transient=[mean(max(flux,0),1);mean(max(-flux,0),1)];
    transient=conv2(transient,[.25 .5 .25],'same');
    features=struct('time',time,'bandsHz',bands,'frequencyEdges',edges, ...
        'shapeDB',shape,'meanSpectrumDB',mean(shape,2),'ridgeLog2Hz',ridge, ...
        'logBandEnvelopeDB',envelope,'relativeBandPowerDB',mean(envelope,2), ...
        'modulation',modulation(:,2:33),'transient',transient,'duration',duration);
end
