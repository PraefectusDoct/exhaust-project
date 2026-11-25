function [texture,whine,summary]=renderEngineTexture(result,time,rpm,options,source)
%RENDERENGINETEXTURE Synthesize fresh noise from RPM-conditioned residual PSDs.
% No recording waveform is replayed. Query RPM is clamped to the observed
% range; source RPM inferred from tone motion is explicitly an estimate.
count=numel(time);texture=zeros(count,1);whine=texture;
summary=struct('used',false,'method',"Static residual spectrum", ...
    'rpmAnchors',[],'sourceRPMMeasured',false);
if ~isfield(result,'residual') || numel(result.residual)<256 || ...
        isempty(source.sourceTime),return;end
fs=result.Fs;
sourceRPM=source.sourcePitch*options.referenceRPM;
if isfield(options,'sourceRPMTime') && isfield(options,'sourceRPMValues')
    sourceRPM=interp1(options.sourceRPMTime,options.sourceRPMValues,source.sourceTime,'linear','extrap');
end
persistent cachedResidual cachedKey cachedAtlas
key=struct('fs',fs,'time',source.sourceTime,'rpm',sourceRPM);
if isempty(cachedAtlas) || ~isequaln(cachedResidual,result.residual) || ~isequaln(cachedKey,key)
    width=min(2048,2^floor(log2(numel(result.residual))));
    [~,frequency,clock,power]=spectrogram(result.residual,hann(width,'periodic'), ...
        floor(.75*width),width,fs,'psd');
    frameRPM=interp1(source.sourceTime,sourceRPM,clock,'linear','extrap');
    frameRPM=max(min(sourceRPM),min(max(sourceRPM),frameRPM));
    if max(frameRPM)-min(frameRPM)<30
        anchors=mean(frameRPM);spectra=mean(power,2);
    else
        anchors=linspace(min(frameRPM),max(frameRPM),min(12,numel(clock)));
        [~,bins]=min(abs(frameRPM(:)-anchors),[],2);
        spectra=zeros(numel(frequency),numel(anchors));observed=false(size(anchors));
        for k=1:numel(anchors)
            selected=bins==k;observed(k)=any(selected);
            if observed(k),spectra(:,k)=mean(power(:,selected),2);end
        end
        if sum(observed)>1
            query=max(min(anchors(observed)),min(max(anchors(observed)),anchors));
            spectra=interp1(anchors(observed),spectra(:,observed)',query,'linear')';
        else
            spectra=repmat(mean(power,2),1,numel(anchors));
        end
    end
    cachedAtlas=struct('width',width,'frequency',frequency,'rpm',anchors, ...
        'power',max(0,spectra));cachedKey=key;cachedResidual=result.residual;
end
atlas=cachedAtlas;n=atlas.width;f=atlas.frequency;
mix=ones(size(f));assignment=zeros(size(f));level=1;
model=result.model;
if isfield(model,'noiseMixByFrequency')
    mix=interp1(model.noiseFrequencies,model.noiseMixByFrequency,f,'linear',0);
end
if isfield(model,'residualWhineWeights')
    assignment=interp1(model.noiseFrequencies,model.residualWhineWeights,f,'linear',0);
    assignment=max(0,min(1,assignment));
end
if isfield(model,'noiseMix'),level=model.noiseMix;end
% Independent random frames use a root-sum-square window denominator. This
% preserves expected noise power, unlike waveform-reconstruction COLA gains.
hop=n/4;window=sqrt(hann(n,'periodic'));padding=n/2;
total=count+2*padding+n;allNoise=zeros(total,1);assigned=allNoise;weight=allNoise;
stream=RandStream('mt19937ar','Seed',42);
for first=1:hop:count+padding
    sample=max(1,min(count,round(first+n/2-padding)));
    query=max(min(atlas.rpm),min(max(atlas.rpm),rpm(sample)));
    if isscalar(atlas.rpm),shape=atlas.power;
    else,shape=interp1(atlas.rpm,atlas.power',query,'linear')';end
    spectrum=sqrt(max(0,shape)*fs*n/2).*mix*level.* ...
        exp(2i*pi*rand(stream,size(f)));
    spectrum(1)=0;spectrum(end)=real(spectrum(end));
    whole=[spectrum;conj(spectrum(end-1:-1:2))];
    positivePart=spectrum.*assignment;
    part=[positivePart;conj(positivePart(end-1:-1:2))];
    indices=first+(0:n-1);
    allNoise(indices)=allNoise(indices)+real(ifft(whole)).*window;
    assigned(indices)=assigned(indices)+real(ifft(part)).*window;
    weight(indices)=weight(indices)+window.^2;
end
indices=padding+(1:count);denominator=sqrt(max(weight(indices),eps));
whine=assigned(indices)./denominator;
texture=(allNoise(indices)-assigned(indices))./denominator;
summary.used=true;summary.method="RPM-conditioned residual PSD; fresh random phases";
summary.rpmAnchors=atlas.rpm;
end
