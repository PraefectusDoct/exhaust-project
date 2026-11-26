function fig = enginePreviewUI
% Open the comparison window, or bring the existing window forward.
    if isempty(which('hann'))
        error('EnginePreview:MissingSignalProcessingToolbox', ...
            ['Engine Preview requires Signal Processing Toolbox. MATLAB cannot find hann. ' ...
             'Install the toolbox for this MATLAB release, or check the MATLAB path if it is already installed.']);
    end
    tag = 'ExhaustProjectEnginePreview';
    fig = findall(groot,'Type','figure','Tag',tag);
    if ~isempty(fig)
        figure(fig(1));
        return
    end
    addpath(fullfile(fileparts(mfilename('fullpath')),'internal'));
    fig = uifigure('Name','Engine preview','Tag',tag,'Position',[80 80 1080 730], ...
        'AutoResizeChildren','off');
    outer = uigridlayout(fig,[2 1],'RowHeight',{'1x',28},'Padding',[4 4 4 4]);
    tabs = uitabgroup(outer);
    tabs.Layout.Row=1;
    footer=uigridlayout(outer,[1 3],'ColumnWidth',{330,'1x',360},'Padding',[0 0 0 0]);
    footer.Layout.Row=2;
    barParent=uipanel(footer,'BorderType','none');
    barParent.Layout.Column=1;
    progressParent=uipanel(footer,'BorderType','none');
    progressParent.Layout.Column=3;
    tasks=EngineTaskView(progressParent,fig,barParent);
    setappdata(fig,'EngineTasks',tasks);
    compareTab = uitab(tabs,'Title','Recording and reconstruction');
    simulationTab = uitab(tabs,'Title','Throttle simulation');
    componentTab = uitab(tabs,'Title','Candidate components');
    tabs.SelectionChangedFcn=@tabChanged;
    main = uigridlayout(compareTab,[3 2],'ColumnWidth',{'3x','7x'},'RowHeight',{'1x',0,64});
    controls = uigridlayout(main,[20 2]);
    controls.Layout.Row = 1;
    controls.Layout.Column = 1;
    controls.ColumnWidth = {'1x','1x'};
    controls.RowHeight = {24,28,24,28,24,28,24,28,30,26,28,24,100,30,38,40,24,26,28,500};
    controls.Scrollable = 'on';
    recording = fullfile(engineAudioFolder(),'sounds.mp3');
    durationSeconds = []; % Cached for the active recording.
    fileLabel = uilabel(controls,'Text','Recording');
    fileLabel.Layout.Column = [1 2];
    fileButton = uibutton(controls,'Text','sounds.mp3','ButtonPushedFcn',@chooseFile);
    fileButton.Tag='SourceRecordingPath';fileButton.UserData=recording;
    fileButton.Layout.Column = [1 2];
    uilabel(controls,'Text','Start (s)'); uilabel(controls,'Text','End (s)');
    from = numberField(0,[0 Inf]); until = numberField(3.2,[0 Inf]);
    from.Tag = 'SourceStart'; until.Tag = 'SourceEnd';
    from.ValueChangedFcn = @clampTime;
    until.ValueChangedFcn = @clampTime;
    uilabel(controls,'Text','Window (ms)'); uilabel(controls,'Text','Base tones');
    windowMs = numberField(65,[0 Inf]); tones = numberField(48,[1 Inf]);
    uilabel(controls,'Text','Low (Hz)'); uilabel(controls,'Text','High (Hz)');
    low = numberField(30,[0 Inf]); high = numberField(20000,[0 Inf]);
    runButton = uibutton(controls,'Text','Reconstruct','ButtonPushedFcn',@refresh);
    runButton.Layout.Column = [1 2];
    uilabel(controls,'Text','Playback'); uilabel(controls,'Text','Level (0–1)');
    mode = uidropdown(controls,'Items',{'Compare','Reference','Reconstruction','Steady','Sweep'});
    volume = numberField(.25,[0 1]);
    uilabel(controls,'Text','Inspect window');
    selector = uispinner(controls,'Limits',[1 Inf],'Value',1,'RoundFractionalValues','on', ...
        'ValueChangedFcn',@selectFrame);
    toneTable = uitable(controls,'ColumnName',{'Hz','Amplitude','Candidate'},'RowName',[]);
    toneTable.Layout.Column = [1 2];
    playButton = uibutton(controls,'Text','Play','ButtonPushedFcn',@listen);
    stopButton = uibutton(controls,'Text','Stop','ButtonPushedFcn',@stopAudio);
    status = uilabel(controls,'Text','','WordWrap','on');
    status.Layout.Column = [1 2];
    reviewed = uicheckbox(controls,'Text','Enable simulation','Value',true, ...
        'ValueChangedFcn',@reviewChanged,'Enable','off','Tag','ReviewedSource');
    reviewed.Layout.Column = [1 2];
    comparisonDiagnosticsPanel=uipanel(controls,'BorderType','none','AutoResizeChildren','off');
    comparisonDiagnosticsPanel.Layout.Row=20;comparisonDiagnosticsPanel.Layout.Column=[1 2];
    comparisonDiagnostics=uigridlayout(comparisonDiagnosticsPanel,[1 1],'Padding',[0 0 0 0]);
    tracking = uicheckbox(controls,'Text','Track tones','Value',true);
    tracking.Layout.Row=17;tracking.Layout.Column=1;
    chirps = uicheckbox(controls,'Text','Fit chirps','Value',true);
    chirps.Layout.Row=17;chirps.Layout.Column=2;
    multiband = uicheckbox(controls,'Text','Multiband','Value',true);
    multiband.Layout.Row=18;multiband.Layout.Column=1;
    noiseLabel=uilabel(controls,'Text','Residual noise mix');
    noiseLabel.Layout.Row=18;noiseLabel.Layout.Column=2;
    noiseMix = uieditfield(controls,'numeric','Value',.25,'Limits',[0 1]);
    noiseMix.Layout.Row=19;noiseMix.Layout.Column = [1 2];
    reviewed.Parent = controls;
    reviewed.Layout.Row = 16;
    reviewed.Layout.Column = [1 2];

    canvas = uipanel(main,'BorderType','none');
    canvas.Layout.Row = 1;
    canvas.Layout.Column = 2;
    workspace = uigridlayout(canvas,[2 1],'RowHeight',{112,'1x'});
    refinement = reconstructionOptionsPanel(workspace);
    plots = uipanel(workspace,'BorderType','none');
    tiles = tiledlayout(plots,3,1,'TileSpacing','compact','Padding','compact');
    original = nexttile(tiles);
    strip = nexttile(tiles);
    rebuilt = nexttile(tiles);
    colormap(fig,turbo(256));
    linkaxes([strip rebuilt],'x');
    helpBar = uigridlayout(main,[1 2],'ColumnWidth',{220,'1x'});
    helpBar.Layout.Row = 3;
    helpBar.Layout.Column = [1 2];
    topics = {
        fileButton, 'Recording', 'Choose the source audio file. A new recording opens with its first two seconds selected, or its full length if shorter.'
        from, 'Start (s)', 'First time to include, in seconds from the start of the recording. Entered times beyond the recording snap to its end.'
        until, 'End (s)', 'End of the excerpt, in seconds from the start of the recording. Enter a time later than Start. A value past the end snaps to the file duration.'
        windowMs, 'Window (ms)', 'Length of each tone-fitting window. Shorter windows follow pitch changes faster. Longer windows separate nearby pitches better. Zero fits one window across the excerpt.'
        tones, 'Base tones', 'Fallback tone budget when multiband analysis is disabled. The refinement controls above the waveform set independent low and high band budgets.'
        low, 'Low (Hz)', 'Lowest frequency to consider when finding tones. Raise this value to leave low rumble out of the reconstruction.'
        high, 'High (Hz)', 'Highest frequency to consider when finding tones. Keep it above Low. Lowering it can remove high-frequency whine.'
        runButton, 'Reconstruct', 'Apply the current time and tone settings, rebuild the audio, and update both spectrograms.'
        mode, 'Playback', 'Compare plays the selected original excerpt then its reconstruction. Neither receives an added ending. Steady uses the middle window; Sweep changes its pitch and level. Only simulation presets add a throttle-release ending.'
        volume, 'Level (0–1)', 'Playback volume. Zero is silent and one is the maximum. The original and reconstruction use a common gain for comparison.'
        selector, 'Inspect window', 'Choose a fitted window by number. Its time span appears above the spectrograms and its tones appear in the table.'
        toneTable, 'Tone table', 'Each row is one sine wave fitted in the selected window. Hz is its frequency. Amplitude is its fitted strength in the normalized recording.'
        playButton, 'Play', 'Play the last completed preview using the selected playback mode and level.'
        stopButton, 'Stop', 'Stop the current playback. Press Play to listen again from the beginning.'
        strip, 'Reference windows', 'Click a dot to inspect that analysis window. The circle marks its center. The upper bar shows the high-frequency source window and the lower bar shows the nearest longer low-frequency window. The table combines tones on the selected high-frequency time grid.'
        original, 'Recording overview', 'Waveform of the full recording. Vertical markers show the selected start and end. Candidate components contains all five spectrograms.'
        rebuilt, 'Excerpt waveforms', 'Selected original and reconstruction waveforms on the same amplitude and time scale. Spectral comparisons are on Candidate components.'
        reviewed, 'Enable simulation', 'On by default. Allow simulation from the completed reconstruction. Generation after source changes also requires Automatically generate after edits in the simulation tab; otherwise click Generate simulation when ready.'
        tracking, 'Track tones', 'Link related frequency peaks between analysis windows to reduce sudden changes in fitted tones.'
        chirps, 'Fit chirps', 'Fit frequency changes inside each analysis window. This can improve a rising whine; estimates may also follow interference.'
        multiband, 'Multiband', 'Frequencies below 1500 Hz use twice the selected window length. Higher frequencies use the selected length. Reference markers show the shorter windows.'
        noiseMix, 'Residual noise mix', 'Mix synthetic noise shaped like the residual left after tone fitting. The residual may include road and wind noise. Zero keeps only fitted tones.'
    };
    helpMenu = uidropdown(helpBar,'Items',[{'Control help…'}; topics(:,2)], ...
        'Tooltip','Select a control to read its explanation.','ValueChangedFcn',@showHelp);
    helpText = uilabel(helpBar,'WordWrap','on');
    showHelp();
    for row = 1:size(topics,1)
        target = topics{row,1};
        if isprop(target,'Tooltip'), target.Tooltip = topics{row,3}; end
        menu = uicontextmenu(fig);
        uimenu(menu,'Text',['Explain ' topics{row,2}], ...
            'MenuSelectedFcn',@(src,event) openHelp(topics{row,2}));
        target.ContextMenu = menu;
    end
    player = [];
    data = [];
    sourceRevision = 0;
    origin = 0;
    centers = [];
    selected = [];
    span = [];
    spanLow = [];
    simulationUI = engineSimulationTab(simulationTab,@getResult,@stopComparison,@useCurrentReconstruction,tasks);
    setappdata(fig,'EngineSimulationUI',simulationUI);
    setappdata(fig,'EngineGetResult',@getResult);
    setappdata(fig,'EngineLoadRecording',@loadRecording);
    fig.SizeChangedFcn=@layoutChanged;
    componentUI = engineComponentsTab(componentTab,@getResult,@reclassify,@stopAll,@compareReferences);
    diagnosticsOwners={struct('diagnosticsHost',comparisonDiagnostics,'diagnosticsPanel',comparisonDiagnosticsPanel,'diagnosticsGrid',controls,'diagnosticsRow',20), ...
        simulationUI,componentUI};
    [firstSpectrum,firstGauge,firstSpeed,firstFuel,firstPosition]=initializeDiagnostics(comparisonDiagnostics,true);
    [simulationSpectrum,~]=initializeDiagnostics(simulationUI.diagnosticsHost,false);
    [candidateSpectrum,candidateGauge,candidateSpeed,candidateFuel,candidatePosition]=initializeDiagnostics(componentUI.diagnosticsHost,true);
    spectrum=EngineLiveSpectrumGroup({firstSpectrum,simulationSpectrum,candidateSpectrum});
    setappdata(fig,'EngineLiveSpectrum',spectrum);
    simulationUI.setGaugeMirrors([firstGauge candidateGauge],[firstSpeed candidateSpeed], ...
        [firstFuel candidateFuel],[firstPosition candidatePosition]);
    sizingDiagnostics=false;
    for ownerNumber=1:numel(diagnosticsOwners)
        diagnosticsOwners{ownerNumber}.diagnosticsPanel.SizeChangedFcn=@settledLayout;
    end
    tabChanged();
    styleEngineButtons(fig);
    fig.CloseRequestFcn = @closeWindow;
    refresh();

    function [liveSpectrum,gauge,speedGauge,fuelGauge,positionGauge]=initializeDiagnostics(host,makeGauge)
        host.RowHeight={140,300,30};host.RowSpacing=6;
        spectrumPanel=uipanel(host,'BorderType','none');spectrumPanel.Layout.Row=1;
        liveSpectrum=EngineLiveSpectrum(spectrumPanel);
        if makeGauge
            [gauge,speedGauge,fuelGauge,positionGauge]=createEngineGaugeCluster(host);
        else
            gauge=simulationUI.gaugeAxes;
            speedGauge=simulationUI.speedGaugeAxes;
            fuelGauge=simulationUI.fuelGaugeAxes;
            positionGauge=simulationUI.positionGaugeAxes;
        end
        if makeGauge
            disclaimer=uilabel(host,'Text','Gauges follow Throttle simulation.', ...
                'WordWrap','on','HorizontalAlignment','center','FontSize',10);
            disclaimer.Layout.Row=3;
        end
    end

    function tabChanged(varargin)
        sizeDiagnostics();
        simulationUI.align(true);
    end

    function settledLayout(varargin)
        if ~isgraphics(fig),return;end
        sizeDiagnostics();
        controller=getappdata(fig,'EngineSimulationUI');
        if ~isempty(controller),controller.align(true);end
        if ~isempty(controller) && isfield(controller,'refreshInstruments'),controller.refreshInstruments();end
    end

    function sizeDiagnostics(varargin)
        if sizingDiagnostics,return;end
        sizingDiagnostics=true;
        try
            for index=1:numel(diagnosticsOwners)
                owner=diagnosticsOwners{index};
                width=max(100,round(owner.diagnosticsPanel.InnerPosition(3)));
                cluster=findall(owner.diagnosticsHost,'Tag','EngineGaugeCluster');
                height=(width-4)/2;
                if ~isempty(cluster)
                    rpm=findall(cluster,'Tag','RPMGauge');speed=findall(cluster,'Tag','SpeedGauge');
                    fuel=findall(cluster,'Tag','FuelGauge');
                    positionGauge=findall(cluster,'Tag','PositionGauge');
                    if width<480
                        cluster.RowHeight={'1x','1x',82,100};
                        rpm.Layout.Row=1;rpm.Layout.Column=1;speed.Layout.Row=2;speed.Layout.Column=1;
                        fuel.Layout.Row=3;fuel.Layout.Column=1;
                        positionGauge.Layout.Row=4;positionGauge.Layout.Column=1;
                        cluster.ColumnWidth={'1x'};height=2*width+12+82+100;
                    else
                        cluster.ColumnWidth={'1x','1x'};
                        rpm.Layout.Row=1;rpm.Layout.Column=1;speed.Layout.Row=1;speed.Layout.Column=2;
                        fuel.Layout.Row=2;fuel.Layout.Column=[1 2];
                        positionGauge.Layout.Row=3;positionGauge.Layout.Column=[1 2];
                        cluster.RowHeight={'1x',82,100};height=height+8+82+100;
                    end
                end
                rows={140,height,30};
                total=140+height+30+12;
                if ~isequal(owner.diagnosticsHost.RowHeight,rows)
                    owner.diagnosticsHost.RowHeight=rows;
                end
                heights=owner.diagnosticsGrid.RowHeight;
                if abs(heights{owner.diagnosticsRow}-total)>.5
                    heights{owner.diagnosticsRow}=total;
                    owner.diagnosticsGrid.RowHeight=heights;
                end
            end
        catch err
            sizingDiagnostics=false;
            rethrow(err)
        end
        sizingDiagnostics=false;
    end

    function layoutChanged(varargin)
        if exist('sizingDiagnostics','var'),sizeDiagnostics();end
        controller=getappdata(fig,'EngineSimulationUI');
        if ~isempty(controller),controller.align(true);end
    end

    function result = getResult()
        result = data;
    end

    function reclassify(engineMax,whineMin,options)
        if nargin<3,options=struct;end
        if isempty(data), error('Reconstruct a recording first.'); end
        stopAll();
        simulationUI.setReviewed(false);
        revision=sourceRevision;
        tasks.run('grouping',@EngineWorkModel.grouping,{data,engineMax,whineMin,options}, ...
            @(output)groupingReady(output,revision),@(err)reconstructionFailed(err));
    end

    function compareReferences(onReady,onFailed)
        try
            options=struct;
            guides=[1500 2000];
            if ~isempty(data) && isfield(data,'candidateGuides'),guides=data.candidateGuides;end
            if ~isempty(data) && isfield(data,'componentGrouping')
                options.TrackConfidence=data.componentGrouping.trackConfidence;
                options.ResidualWhineMax=data.componentGrouping.residualWhineMax;
            end
            tasks.run('referenceComparison',@EngineWorkModel.referenceComparison, ...
                {engineAudioFolder(),guides,options},onReady,onFailed);
        catch err
            onFailed(err);
        end
    end

    function groupingReady(output,revision)
        if revision~=sourceRevision,return;end
        data=output;
        componentUI.refresh();
        selectFrame();
        simulationUI.setReviewed(reviewed.Value);
    end

    function stopAll()
        stopAudio();
        simulationUI.stop();
    end

    function stopComparison()
        stopAudio();
        componentUI.close();
    end

    function reviewChanged(~,~)
        simulationUI.setReviewed(reviewed.Value);
        if reviewed.Value,tabs.SelectedTab=simulationTab;tabChanged();end
    end

    function useCurrentReconstruction()
        if isempty(data),error('Reconstruct a recording first.');end
        reviewed.Value = true;
        simulationUI.setReviewed(true);
    end

    function clampTime(field,~)
        if ~isempty(durationSeconds)
            field.Value = min(field.Value,durationSeconds);
        end
    end

    function seconds = decodedDuration(path)
        % MP3 container metadata may count encoder padding removed by audioread.
        [samples,rate] = audioread(path);
        seconds = size(samples,1)/rate;
    end

    function openHelp(topic)
        helpMenu.Value = topic;
        showHelp();
    end

    function showHelp(varargin)
        item = strcmp(topics(:,2),helpMenu.Value);
        if any(item)
            helpText.Text = topics{item,3};
        else
            helpText.Text = 'Choose a control here, or right-click it and select Explain.';
        end
    end

    function field = numberField(value,limits)
        field = uieditfield(controls,'numeric','Limits',limits,'Value',value);
    end

    function chooseFile(~,~)
        [name,path] = uigetfile({'*.mp3;*.wav;*.m4a;*.flac','Audio recordings'}, ...
            'Select source recording',recording);
        if isequal(name,0), return; end
        try
            loadRecording(fullfile(path,name),[]);
        catch err
            status.Text = err.message;
        end
    end

    function loadRecording(path,bounds)
        seconds=decodedDuration(path);
        recording=path;durationSeconds=seconds;
        [~,name,extension]=fileparts(path);
        fileButton.Text=[name extension];fileButton.UserData=recording;
        if isempty(bounds),bounds=[0 min(2,seconds)];end
        from.Value=min(seconds,max(0,bounds(1)));
        until.Value=min(seconds,max(0,bounds(2)));
        refresh();
    end

    function refresh(varargin)
        sourceRevision=sourceRevision+1;
        revision=sourceRevision;
        tasks.cancel('grouping');
        stopAudio();
        reviewed.Enable = 'off';
        simulationUI.setReviewed(false);
        runButton.Enable = 'on';
        playButton.Enable = 'off';
        status.Text = 'Reconstructing…';
        drawnow nocallbacks
        try
            if isempty(durationSeconds), durationSeconds = decodedDuration(recording); end
            clampTime(from,[]);
            clampTime(until,[]);
            if until.Value <= from.Value
                error('End must be later than Start. This recording ends at %.4f s.',durationSeconds);
            end
            curve = [0 1 .7; .4 1 .7; 1.8 1.5 1; 2 1.15 .8; 3 1.6 1];
            options = refinement.getOptions();
            options.UseTracking = tracking.Value;
            options.UseChirps = chirps.Value;
            options.UseMultiband = multiband.Value;
            options.NoiseMix = noiseMix.Value;
            tasks.run('reconstruction',@EngineWorkModel.reconstruction, ...
                {recording,[from.Value until.Value],tones.Value,-55,[low.Value high.Value], ...
                curve,windowMs.Value,options}, ...
                @(output)reconstructionReady(output,revision),@reconstructionFailed);
        catch err
            reconstructionFailed(err);
        end
    end

    function reconstructionReady(output,revision)
        if revision~=sourceRevision,return;end
        try
            candidate=output.result;s=output.section;
            simulationUI.setReviewed(false);
            limits = [s.time(1),s.time(end)+1/s.Fs];
            fullAudio=output.fullAudio;rate=output.rate;
            plot(original,(0:numel(fullAudio)-1)/rate,fullAudio);
            xline(original,limits(1),'--','Start');xline(original,limits(2),'--','End');
            title(original,'Recording overview and selected times');ylabel(original,'Amplitude');
            xlabel(original,'Recording time (s)');xlim(original,[0 numel(fullAudio)/rate]);
            plot(rebuilt,s.time,candidate.reference,s.time,candidate.reconstruction);
            title(rebuilt,'Selected excerpt and reconstruction');ylabel(rebuilt,'Amplitude');
            legend(rebuilt,{'Original','Reconstruction'},'Location','northeast');
            xlim(rebuilt,limits);
            xlabel(rebuilt,'Time in source recording (s)');
            data = candidate;
            data.sourceStartSeconds = limits(1);
            componentUI.refresh();
            origin = limits(1);
            centers = origin+data.frameStartSeconds+data.frameDuration/2;
            cla(strip);
            hold(strip,'on');
            span = plot(strip,[0 0],[0.45 0.45],'-','LineWidth',4);
            spanLow = plot(strip,[NaN NaN],[0.2 0.2],'-','LineWidth',4);
            plot(strip,centers,ones(size(centers)),'.','MarkerSize',8);
            selected = plot(strip,centers(1),1,'o','LineWidth',2);
            hold(strip,'off');
            strip.YTick = []; ylim(strip,[0 1.6]); xlim(strip,limits);
            strip.ButtonDownFcn = @pickFrame;
            set(strip.Children,'HitTest','off');
            selector.Limits = [1 max(2,numel(centers))];
            selector.Value = 1;
            selector.Enable = matlab.lang.OnOffSwitchState(numel(centers)>1);
            selectFrame();
            playButton.Enable = 'on';
            reviewed.Enable = 'on';
            simulationUI.setReviewed(reviewed.Value);
            status.Text = sprintf('%.2f–%.2f s   ·   %d windows\nSpectral similarity %.3f', ...
                limits,numel(centers),data.spectralSimilarity);
        catch err
            reconstructionFailed(err);
        end
        runButton.Enable = 'on';
    end

    function reconstructionFailed(err)
        status.Text=err.message;
        runButton.Enable='on';
    end

    function pickFrame(~,~)
        [~,idx] = min(abs(centers-strip.CurrentPoint(1,1)));
        selector.Value = idx;
        selectFrame();
    end

    function selectFrame(varargin)
        if isempty(data), return; end
        idx = selector.Value;
        start = origin+data.frameStartSeconds(idx);
        span.XData = start+[0 data.frameDuration];
        spanLow.XData = [NaN NaN];
        if isfield(data,'bandFrameStartSeconds') && numel(data.bandFrameStartSeconds)>1
            lowStarts = data.bandFrameStartSeconds{1};
            lowDuration = data.bandFrameDurations(1);
            targetCenter = data.frameStartSeconds(idx)+data.frameDuration/2;
            [~,lowIndex] = min(abs(lowStarts+lowDuration/2-targetCenter));
            spanLow.XData = origin+lowStarts(lowIndex)+[0 lowDuration];
        end
        selected.XData = centers(idx);
        frame = data.frameTones{idx};
        if ismember('CandidateGroup',frame.Properties.VariableNames)
            toneTable.Data = [num2cell(frame{:,1:2}),cellstr(string(frame.CandidateGroup))];
        else
            toneTable.Data = frame{:,1:2};
        end
        title(strip,sprintf('Reference windows   ·   %d of %d   ·   %.3f–%.3f s', ...
            idx,numel(centers),start,start+data.frameDuration));
    end

    function listen(~,~)
        try
            stopAudio();
            simulationUI.stop();
            componentUI.close();
            samples = previewAudio(data,lower(string(mode.Value)),volume.Value);
            player = audioplayer(samples,data.Fs);
            player.TimerPeriod=.08;
            spectrum.attach(player,samples,data.Fs,['Recording: ' mode.Value]);
            play(player);
        catch err
            status.Text = err.message;
        end
    end

    function stopAudio(varargin)
        if ~isempty(player), stop(player); end
    end

    function closeWindow(~,~)
        stopAudio();
        simulationUI.close();
        componentUI.close();
        tasks.close();
        if exist('spectrum','var') && ~isempty(spectrum),spectrum.close();end
        delete(fig);
    end
end
