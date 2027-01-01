function estimate=estimateEngineRPM(audio,fs,reference)
%ESTIMATEENGINERPM Follow a V8 firing family. Confidence is evidence, not probability.
% A four-stroke V8 fires four times per crank revolution. Score several
% harmonics above the local floor. Require independent peaks to move a prior.
estimate=struct('time',[],'rpm',[],'prior',[],'confidence',[],'used',false);
if numel(audio)<.18*fs || fs<3000 || ~all(isfinite(audio(:))),return;end
x=engineResample(double(audio(:)),round(fs),4000);
% Work in small blocks so lengthy selections do not allocate a full STFT.
centers=(201:80:numel(x)-199)';
t=(centers-1)/4000;
n=numel(t); if n<2,return;end
anchored=numel(reference.sourceRPMTime)>1;
if anchored
    prior=interp1(reference.sourceRPMTime,reference.sourceRPMValues,t,'linear','extrap');
    candidates=2.^((-30:30)'/144).*prior';
else
    prior=nan(n,1);
    candidates=650*2.^((0:252)'/72).*ones(1,n);
end
m=size(candidates,1);scores=zeros(m,n);support=scores;
window=hann(400,'periodic');orders=[4 8 12 16 20 24];weights=[1 .88 .75 .6 .5 .4];
for first=1:128:n
    idx=first:min(first+127,n);
    block=x((-200:199)'+centers(idx)').*window;
    spectrum=abs(fft(block,2048,1));spectrum=spectrum(1:680,:);
    db=20*log10(max(spectrum,1e-10));
    contrast=db-movmedian(db,81,1);
    strength=min(1,max(0,(contrast-3)/11)).*min(1,max(0,(db-max(db,[],1)+42)/24));
    strength=strength.*10.^((db-movmax(db,15,1))/30);
    for h=1:numel(orders)
        hz=candidates(:,idx)*orders(h)/60;
        bins=min(680,1+round(hz*2048/4000))+680*(0:numel(idx)-1);
        value=strength(bins).*(hz<=1250);
        scores(:,idx)=scores(:,idx)+weights(h)*value;
        support(:,idx)=support(:,idx)+(value>.35);
    end
end
% Track changes relative to the shift template when one is available.
penalty=min(1.6,.055*abs((1:m)'-(1:m)).^1.35);
cost=-scores;
if anchored,cost=cost+.48*((-30:30)'/30).^2;end
back=zeros(m,n,'uint16');running=cost(:,1);
for j=2:n
    [best,from]=min(running+penalty,[],1);
    running=best'+cost(:,j);back(:,j)=from';
end
[~,state]=min(running);path=zeros(n,1);
for j=n:-1:1
    path(j)=state;state=double(back(state,j));
end
linear=sub2ind([m n],path,(1:n)');
other=scores;other(abs((1:m)'-path')<=8)=0;
margin=max(0,scores(linear)-max(other,[],1)');
confidence=min(1,max(0,(scores(linear)-.55)/1.5)).*min(1,margin/.55);
confidence(support(linear)<2)=0;
confidence=movmean(confidence,5);
raw=candidates(linear);
if anchored
    % Fixed idle and rapid template shifts are deliberately protected.
    correction=movmedian(log(raw./prior),3).*min(1,max(0,(confidence-.12)/.55));
    if max(prior)-min(prior)<1,correction(:)=0;end
    rpm=prior.*exp(movmean(correction,5));
    used=any(abs(rpm-prior)>1);
else
    good=confidence>.45;
    used=mean(good)>.55 && nnz(good)>=6;
    rpm=raw;
    if used
        rpm=interp1(t(good),raw(good),max(min(t(good)),min(max(t(good)),t)),'linear');
        rpm=movmedian(rpm,5);
    end
end
estimate=struct('time',t,'rpm',rpm,'prior',prior,'confidence',confidence,'used',used);
end
