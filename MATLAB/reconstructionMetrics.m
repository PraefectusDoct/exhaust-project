function metrics = reconstructionMetrics(result)
% Compare short-time magnitude shape and level in the main audible bands.
    fs=result.Fs;
    n=min(2048,numel(result.reference));
    window=hann(n,'periodic');
    [a,f]=spectrogram(result.reference,window,floor(.75*n),4096,fs);
    b=spectrogram(result.reconstruction,window,floor(.75*n),4096,fs);
    bands=[30 1500;1500 4000;4000 8000;8000 16000];
    valid=bands(:,1)<fs/2;
    bands=bands(valid,:);
    bands(:,2)=min(bands(:,2),fs/2);
    level=zeros(size(bands,1),1);shape=level;
    for k=1:size(bands,1)
        keep=f>=bands(k,1)&f<bands(k,2);
        original=abs(a(keep,:));rebuilt=abs(b(keep,:));
        level(k)=20*log10(max(norm(rebuilt(:)),realmin)/max(norm(original(:)),realmin));
        shape(k)=dot(original(:),rebuilt(:))/max(norm(original(:))*norm(rebuilt(:)),realmin);
    end
    metrics=table(bands(:,1),bands(:,2),level,shape, ...
        'VariableNames',{'LowHz','HighHz','RelativeLevelDb','SpectralSimilarity'});
end
