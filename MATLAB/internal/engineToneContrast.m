function [contrast,baseline]=engineToneContrast(audio,fs,time,hz)
% Local tonal contrast above surrounding power. Use separate control
% excerpts for the noise floor and validation. No label from the input path.
persistent stamps floorDB
files=fullfile(string(engineAudioFolder()),["RTidle.wav","scatpackPull.mp3"]);
edges=[0 2000 3500 5500 8500 12500 Inf];
key=zeros(2,2);
for j=1:2
    item=dir(files(j));
    if ~isempty(item),key(j,:)=[item.bytes item.datenum];end
end
if isempty(stamps) || ~isequal(key,stamps)
    controls=nan(2,numel(edges)-1);
    for j=1:2
        if key(j,1)==0,continue;end
        try
            info=audioinfo(files(j));
            start=round((j-1)*2*info.SampleRate);
            if info.TotalSamples<start+2*info.SampleRate,continue;end
            x=audioread(files(j),[start+1 start+2*info.SampleRate]);
            [db,f]=localContrast(mean(x,2),info.SampleRate);
            for b=1:numel(edges)-1
                values=db(f>=edges(b)&f<edges(b+1),:);
                values=sort(values(:));
                if ~isempty(values),controls(j,b)=values(ceil(.95*numel(values)));end
            end
        catch
            % Optional controls may be inaccessible on another machine.
            continue
        end
    end
    floorDB=mean(controls,1,'omitnan');floorDB(~isfinite(floorDB))=NaN;
    stamps=key;
end
contrast=zeros(size(hz));baseline=contrast;
if isempty(hz) || numel(audio)<.08*fs || all(isnan(floorDB)),return;end
[db,f,t]=localContrast(audio(:),fs);
bins=discretize(max(0,hz),edges);
baseline=reshape(floorDB(bins),size(hz));
contrast=interp2(t,f,db,time,hz,'linear',NaN);
invalid=~isfinite(contrast)|~isfinite(baseline);
contrast(invalid)=0;baseline(invalid)=0;
end

function [db,f,t]=localContrast(x,fs)
width=round(.04*fs);
[~,f,t,p]=spectrogram(x,hann(width,'periodic'),round(.75*width),2^nextpow2(width),fs,'psd');
% A short sweep spreads over adjacent bins. Use the inner neighborhood
% against a wider 500 Hz background to avoid rewarding broadband hiss.
p=max(p,1e-15);
db=10*log10(movmean(p,3,1)./movmean(p,2*round(250/f(2))+1,1));
end
