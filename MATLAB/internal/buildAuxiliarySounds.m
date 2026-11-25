function auxiliary = buildAuxiliarySounds(projectFolder,options)
%BUILDAUXILIARYSOUNDS Cache reconstructed startup/idle sources in memory.
% Only fitted tones plus regenerated residual texture enter the audio fields.
% No original recording samples are retained for simulation playback.
% progressFcn(message,fraction), when supplied, reports the two source fits.
if nargin<2, options=struct; end
defaults=struct('startupBounds',[],'idleBounds',[2 6],'maxTones',24, ...
    'frameMs',65,'ResidualPasses',2,'NoiseMix',.4,'HighNoiseMix',.5);
names=fieldnames(defaults);
for k=1:numel(names)
    if ~isfield(options,names{k}), options.(names{k})=defaults.(names{k}); end
end
persistent sourceCache
if isempty(sourceCache), sourceCache=containers.Map('KeyType','char','ValueType','any'); end
roles=["startup","idle"];
files=["startup.wav","idle.mp3"];
auxiliary=struct;
for index=1:2
    role=roles(index);
    path=fullfile(projectFolder,files(index));
    listing=dir(path);
    if isempty(listing), error('Auxiliary recording not found: %s',path); end
    info=audioinfo(path);
    bounds=options.(role+"Bounds");
    if isempty(bounds), bounds=[0 info.Duration]; end
    bounds=[max(0,bounds(1)),min(info.Duration,bounds(2))];
    if bounds(2)<=bounds(1), error('Invalid %s source bounds.',role); end
    key=sprintf('%s|%.15g|%d|%s|%s',char(path),listing.datenum,listing.bytes, ...
        mat2str(bounds,12),mat2str([options.maxTones options.frameMs ...
        options.ResidualPasses options.NoiseMix options.HighNoiseMix],12));
    if isKey(sourceCache,key)
        source=sourceCache(key);
        source.cacheHit=true;
        report(options,"Using cached reconstructed "+role,index/2);
    else
        report(options,"Reconstructing "+role+" recording",(index-1)/2);
        fitOptions=struct('LowBandTones',options.maxTones, ...
            'HighBandTones',options.maxTones,'ResidualPasses',options.ResidualPasses, ...
            'NoiseMix',options.NoiseMix,'HighNoiseMix',options.HighNoiseMix, ...
            'UseAmplitudeModulation',true,'UseTracking',true,'UseChirps',true, ...
            'UseMultiband',true,'BandSplitHz',1500);
        band=[25 min(18000,.48*info.SampleRate)];
        duration=bounds(2)-bounds(1);
        fit=runEnginePreview(path,bounds,options.maxTones,-50,band, ...
            [0 1 1;duration 1 1],options.frameMs,fitOptions);
        source=struct('audio',fit.reconstruction(:),'Fs',fit.Fs, ...
            'boundsSeconds',bounds,'filePath',string(path), ...
            'modificationStamp',listing.datenum,'sourceBytes',listing.bytes, ...
            'sourceDuration',info.Duration,'reconstructed',true,'cacheHit',false, ...
            'fitSNRdB',fit.fitSNRdB,'spectralSimilarity',fit.spectralSimilarity);
        if role=="idle"
            source.sourceRole="Cammed Hellcat idle candidate";
        else
            source.sourceRole="Normal Challenger startup; exact trim unknown";
        end
        sourceCache(key)=source;
        report(options,"Reconstructed "+role+" recording",index/2);
    end
    auxiliary.(role)=source;
end
auxiliary.note="Reconstructed auxiliary recordings; source labels describe supplied recordings, not verified vehicle identification.";
end

function report(options,message,fraction)
if isfield(options,'progressFcn') && isa(options.progressFcn,'function_handle')
    options.progressFcn(char(message),fraction);
end
end
