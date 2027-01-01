function data=whineMatchFeatures(audio,fs,minHz,shiftTimes)
% Keep absolute clock, peak frequencies and whine-to-engine balance.
width=round(.04*fs);
[~,f,t,p]=spectrogram(audio,hann(width,'periodic'),round(.5*width),2^nextpow2(width),fs,'psd');
edges=logspace(log10(minHz),log10(min(14000,.48*fs)),19);
pooled=zeros(18,numel(t));
for k=1:18
    pooled(k,:)=sum(p(f>=edges(k)&f<edges(k+1),:),1);
end
total=sum(pooled,1);
scale=max(mean(total),realmin);
low=sum(p(f>=60&f<1500,:),1);
band=f>=minHz & f<min(10000,.48*fs);
p=p(band,:);f=f(band);
peaks=p.*(p>circshift(p,1,1)&p>=circshift(p,-1,1));
[power,index]=maxk(peaks,min(5,numel(f)),1);
relative=power./max(sum(p,1),realmin);
level=10*log10(max(total/scale,1e-7));
% Measure the drop time relative to each scheduled gear change using a
% depth-weighted Boltzmann centroid to avoid quantization cliffs near tied dips.
dips=zeros(size(shiftTimes));
for k=1:numel(shiftTimes)
    times=find(abs(t-shiftTimes(k))<=.115);
    if isempty(times), dips(k)=shiftTimes(k); continue; end
    tWin=reshape(t(times),[],1);
    lvlWin=reshape(level(times),[],1);
    sortedLvl=sort(lvlWin);
    q75=sortedLvl(max(1,round(.75*numel(sortedLvl))));
    depth=max(0,q75-lvlWin);
    prom=zeros(size(lvlWin));
    for i=2:numel(lvlWin)-1
        prom(i)=max(0,min(max(lvlWin(1:i)),max(lvlWin(i:end)))-lvlWin(i));
    end
    [~,peakIdx]=max(lvlWin);
    edgeDrop=peakIdx>1 && peakIdx<numel(lvlWin)-1 && ...
        (lvlWin(peakIdx)-min(lvlWin(1:peakIdx)))>.5 && ...
        (lvlWin(peakIdx)-min(lvlWin(peakIdx+1:end)))>=3;
    w=exp((depth-max(depth))/.75).*(depth>.25);
    if (max(prom)<=.35 && ~edgeDrop) || sum(w)<=eps
        dips(k)=mean(tWin);
    else
        dips(k)=sum(w.*tWin)/sum(w);
    end
end
data=struct('time',t,'relativeDB',10*log10(max(pooled/scale,1e-6)), ...
    'levelDB',level,'ridgeHz',reshape(f(index(1,:)),1,[]),'peakHz',f(index), ...
    'peakDB',10*log10(max(power/scale,1e-7)),'peakWeight',relative, ...
    'balanceDB',10*log10(max(scale,eps)/max(mean(low),eps)), ...
    'tonality',sum(relative,1),'dips',dips,'frameWeight',total/max(max(total),eps),'bandEdges',edges);
end
