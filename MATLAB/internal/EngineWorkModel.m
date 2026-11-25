classdef EngineWorkModel
    %ENGINEWORKMODEL Worker-only engine computations; never accesses UI handles.
    methods (Static)
        function output = reconstruction(recording,bounds,maxTones,floorDb,bandHz,curve,frameMs,options,sendProgress)
            sendProgress(struct('Message','Reading and reconstructing recording...','Fraction',.05));
            [candidate,section] = runEnginePreview(recording,bounds,maxTones, ...
                floorDb,bandHz,curve,frameMs,options);
            sendProgress(struct('Message','Preparing recording overview...','Fraction',.9));
            [overview,rate] = audioread(recording);
            overview = mean(overview,2);
            overview = overview/max(max(abs(overview)),eps);
            output = struct('result',candidate,'section',section, ...
                'fullAudio',overview,'rate',rate,'duration',numel(overview)/rate);
            sendProgress(struct('Message','Reconstruction ready','Fraction',1));
        end

        function output = generation(result,points,timelineOptions,audioFolder,varargin)
            if isscalar(varargin)
                auxiliary = [];
                sendProgress = varargin{1};
            else
                auxiliary = varargin{1};
                sendProgress = varargin{2};
            end
            report = @(message,fraction)sendProgress(struct( ...
                'Message',char(message),'Fraction',fraction));
            report('Preparing reconstructed startup and idle sounds...',.05);
            if EngineWorkModel.validAuxiliary(auxiliary,audioFolder)
                report('Using cached startup and idle reconstructions...',.4);
            else
                auxiliary = buildAuxiliarySounds(audioFolder, ...
                    struct('progressFcn',@(message,fraction)report(message,.05+.35*fraction)));
            end
            report('Calculating RPM and gear changes...',.45);
            timeline = simulateEngine(points,timelineOptions);
            report('Rendering engine and whine...',.55);
            renderOptions = timelineOptions;
            renderOptions.auxiliarySounds = auxiliary;
            [audio,fs,diagnostics] = renderEngineSimulation(result,timeline,renderOptions);
            output = struct('timeline',timeline,'audio',audio,'fs',fs, ...
                'diagnostics',diagnostics,'auxiliarySounds',auxiliary);
            report('Simulation ready',1);
        end

        function report = calibration(result,sourcePath,options,sendProgress)
            sendProgress(struct('Message','Fitting first-clip balance...','Fraction',0));
            options.progressFcn = @(step,total,score)sendProgress(struct( ...
                'Message',sprintf('First-clip fit %d/%d, score %.3f',step,total,score), ...
                'Fraction',step/max(1,total)));
            report = calibrateEngineReference(result,sourcePath,options);
            sendProgress(struct('Message','First-clip fit ready','Fraction',1));
        end

        function result = grouping(result,engineMax,whineMin,options,sendProgress)
            sendProgress(struct('Message','Updating candidate groups...','Fraction',.1));
            result = candidateComponents(result,engineMax,whineMin,options);
            sendProgress(struct('Message','Candidate groups ready','Fraction',1));
        end

        function report = referenceComparison(audioFolder,guides,options,sendProgress)
            options.progressFcn=@(message,fraction)sendProgress(struct('Message',message,'Fraction',fraction));
            report=compareEngineReferences(audioFolder,guides,options);
        end

        function report = whineComparison(result,sendProgress)
            report=compareEngineWhine(result,sendProgress);
        end
    end
    methods (Static,Access=private)
        function valid = validAuxiliary(auxiliary,audioFolder)
            valid = false;
            if ~isstruct(auxiliary), return; end
            roles = {'startup','idle'};
            files = {'startup.wav','idle.mp3'};
            for index=1:2
                if ~isfield(auxiliary,roles{index}), return; end
                source = auxiliary.(roles{index});
                required = {'audio','Fs','filePath','modificationStamp','sourceBytes','reconstructed'};
                if ~isstruct(source) || ~all(isfield(source,required)), return; end
                path = fullfile(audioFolder,files{index});
                listing = dir(path);
                if isempty(listing) || ~strcmpi(char(source.filePath),char(path)) || ...
                        source.modificationStamp~=listing.datenum || ...
                        source.sourceBytes~=listing.bytes || ~source.reconstructed || isempty(source.audio)
                    return
                end
            end
            valid = true;
        end
    end
end
