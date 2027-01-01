function api = engineSimulationTab(parent,getResult,stopComparison,requestReview,tasks,gaugeAxes)
% Throttle editor and playback display for a visually reviewed reconstruction.
    if nargin<4, requestReview = []; end
    rpmDefaults=engineRPMDefaults;
    layout = uigridlayout(parent,[2 2],'ColumnWidth',{'3x','7x'},'RowHeight',{'1x',78});
    sidebar = uigridlayout(layout,[3 1],'RowHeight',{1620,146,500},'Scrollable','on');
    settings = uigridlayout(sidebar,[35 2],'RowHeight', ...
        {24,28,24,200,28,24,28,28,24,28,24,28,24,28,24,28,24,28,24,28,24,28,28,28,24,28,24,28,30,30,28,28,100,28,28});
    settings.Scrollable = 'off';
    settings.ColumnWidth = {'1x','1x'};
    labelAt('Preset',1,1);
    preset = uidropdown(settings,'Items',{'Slow acceleration','Flooring','Up and down', ...
        'Startup','Idle','Challenger reference'}, ...
        'ValueChangedFcn',@applyPreset,'Tag','ThrottlePreset');
    labelAt('Duration (s)',2,1);
    duration = field(12,[.2 Inf]); duration.Tag = 'SimulationDuration';
    tableLabel = uilabel(settings,'Text','Throttle: edit cells or drag plot markers');
    tableLabel.Layout.Column = [1 2];
    pointTable = uitable(settings,'ColumnName',{'Time (s)','Throttle (0-1)'}, ...
        'ColumnEditable',[true true],'RowName',[],'CellEditCallback',@editTable, ...
        'CellSelectionCallback',@selectTable,'Tag','ThrottlePoints');
    pointTable.Layout.Row = 4; pointTable.Layout.Column = [1 2];
    addButton = uibutton(settings,'Text','Add point','ButtonPushedFcn',@addPoint);
    deleteButton = uibutton(settings,'Text','Delete point','ButtonPushedFcn',@deletePoint);
    labelAt('Selected time (s)',6,1); labelAt('Throttle (%)',6,2);
    pointTime = field(0,[0 12]); throttle = field(0,[0 100]);
    pointTime.ValueChangedFcn = @slidePoint; throttle.ValueChangedFcn = @slidePoint;
    pointTime.Tag = 'ThrottlePointTime'; throttle.Tag = 'ThrottlePointValue';
    labelAt('Sound component',8,1);
    soundComponent = uidropdown(settings, ...
        'Items',{'All','Engine candidate','Whine candidate','Unassigned'}, ...
        'ItemsData',{'all','engine','whine','unassigned'},'Value','all', ...
        'ValueChangedFcn',@commitPoints,'Tag','SimulationComponent');
    labelAt('Source RPM anchor',9,1); labelAt('Simulated idle RPM',9,2);
    referenceRPM = field(rpmDefaults.manualReferenceRPM,[1 Inf]); idle = field(rpmDefaults.runningIdleRPM,[1 Inf]);
    referenceRPM.Tag = 'ReferenceRPM'; idle.Tag = 'IdleRPM';
    labelAt('Full-load shift RPM',11,1); labelAt('RPM ceiling',11,2);
    shift = field(rpmDefaults.automaticShiftRPM,[1 Inf]);
    ceiling = field(rpmDefaults.hellcatMaxRPM,[1 Inf]);
    shift.Tag = 'ShiftRPM'; ceiling.Tag = 'MaxRPM';
    labelAt('Number of gears',13,1); labelAt('Starting gear',13,2);
    gears = field(8,[1 Inf]); initialGear = field(1,[1 Inf]);
    gears.Tag = 'GearCount'; initialGear.Tag = 'InitialGear';
    labelAt('Starting RPM',15,1); labelAt('Playback volume',15,2);
    initialRPM = field(rpmDefaults.runningIdleRPM,[1 Inf]); volume = field(.25,[0 1]);
    initialRPM.Tag = 'InitialRPM';
    volume.Tag='PlaybackVolume';
    labelAt('Engine strength',17,1); labelAt('Whine strength',17,2);
    engineStrength = field(1,[0 4]); whineStrength = field(1,[0 4]);
    engineStrength.Tag = 'EngineStrength'; whineStrength.Tag = 'WhineStrength';
    labelAt('RPM sensitivity',19,1);
    rpmSensitivity = field(1,[.1 3]); rpmSensitivity.Tag = 'RPMSensitivity';
    labelAt('Transient whine',21,1);
    transientWhine = field(.35,[0 2]); transientWhine.Tag='TransientWhineStrength';
    spectralEvolution=uicheckbox(settings,'Text','Evolve spectrum with RPM','Value',true, ...
        'ValueChangedFcn',@commitPoints,'Tag','SpectralEvolution');
    transientWhine.ValueChangedFcn=@commitPoints;
    includeUnassigned=uicheckbox(settings,'Text','Include unassigned audio','Value',true, ...
        'Tag','IncludeUnassignedAudio','ValueChangedFcn',@commitPoints);
    includeUnassigned.Layout.Row=23;includeUnassigned.Layout.Column=[1 2];
    labelAt('Downshift whine weight',24,1);
    downshiftWhine=field(.5,[0 2]);downshiftWhine.Tag='DownshiftWhineStrength';
    downshiftWhine.ValueChangedFcn=@commitPoints;
    downshiftWhine.Layout.Row=24;downshiftWhine.Layout.Column=2;
    labelAt('Unassigned strength',25,1);labelAt('Unassigned pitch response',25,2);
    unassignedStrength=field(1,[0 4]);unassignedStrength.Tag='UnassignedStrength';
    unassignedPitch=field(1,[0 1.5]);unassignedPitch.Tag='UnassignedPitchSensitivity';
    unassignedStrength.Layout.Row=26;unassignedStrength.Layout.Column=1;
    unassignedPitch.Layout.Row=26;unassignedPitch.Layout.Column=2;
    labelAt('Unassigned RPM level',27,1);
    unassignedRPM=field(0,[-1 1]);unassignedRPM.Tag='UnassignedRPMExponent';
    unassignedRPM.Layout.Row=28;unassignedRPM.Layout.Column=1;
    textureEvolution=uicheckbox(settings,'Text','Evolve noise with RPM','Value',true, ...
        'Tag','TextureEvolution','ValueChangedFcn',@commitPoints);
    textureEvolution.Layout.Row=28;textureEvolution.Layout.Column=2;
    unassignedStrength.ValueChangedFcn=@commitPoints;
    unassignedPitch.ValueChangedFcn=@commitPoints;unassignedRPM.ValueChangedFcn=@commitPoints;
    diagnosticsButton=uibutton(settings,'Text','View first-clip fit diagnostics', ...
        'Tag','ViewFitDiagnostics','ButtonPushedFcn',@viewFitDiagnostics);
    diagnosticsButton.Layout.Row=29;diagnosticsButton.Layout.Column=[1 2];
    whineCompare=uibutton(settings,'Text','Compare first-pull whine', ...
        'Tag','CompareMatchedWhine','ButtonPushedFcn',@compareWhine);
    whineCompare.Layout.Row=30;whineCompare.Layout.Column=[1 2];
    useWhineFit=uicheckbox(settings,'Text','Use matched whine fit','Value',false, ...
        'Enable','off','Tag','UseMatchedWhineFit','ValueChangedFcn',@commitPoints);
    useWhineFit.Layout.Row=31;useWhineFit.Layout.Column=[1 2];
    useSourceAnchors=uicheckbox(settings,'Text','Use recording RPM anchors','Value',true, ...
        'Tag','UseSourceRPMAnchors','ValueChangedFcn',@sourceAnchorChanged);
    useSourceAnchors.Layout.Row=32;useSourceAnchors.Layout.Column=[1 2];
    sourceNote=uilabel(settings,'Text','Source RPM calibration pending.','WordWrap','on', ...
        'Tag','SourceRPMCalibrationNote');
    sourceNote.Layout.Row=33;sourceNote.Layout.Column=[1 2];
    sourceDetails=uibutton(settings,'Text','RPM reference details / road-speed hypotheses', ...
        'Tag','SourceRPMDetails','ButtonPushedFcn',@showSourceDetails);
    sourceDetails.Layout.Row=34;sourceDetails.Layout.Column=[1 2];
    labelAt('Starting fuel (US gal)',35,1);
    startingFuel=field(rpmDefaults.fuelTankGallons,[0 rpmDefaults.fuelTankGallons]);
    startingFuel.Tag='StartingFuelGallons';
    startingFuel.Layout.Row=35;startingFuel.Layout.Column=2;
    startingFuel.ValueChangedFcn=@updateFuel;
    settings.RowHeight=[settings.RowHeight {28,28}];
    dynamicWhine=uicheckbox(settings,'Text','Model boost and individual whine tones', ...
        'Tag','DynamicWhine','Value',true,'ValueChangedFcn',@commitPoints);
    dynamicWhine.Layout.Row=36;dynamicWhine.Layout.Column=[1 2];
    detailWhine=uicheckbox(settings,'Text','Crank ripple and intake resonance', ...
        'Tag','MechanicalWhineDetail','Value',true,'ValueChangedFcn',@commitPoints);
    detailWhine.Layout.Row=37;detailWhine.Layout.Column=[1 2];
    labelAt('First-clip reference fit',19,2);
    calibrateButton=uibutton(settings,'Text','Fit first-clip balance', ...
        'ButtonPushedFcn',@calibrateReference,'Tag','CalibrateReference');
    calibrateButton.Layout.Row=20;calibrateButton.Layout.Column=2;
    engineStrength.ValueChangedFcn = @commitPoints;
    whineStrength.ValueChangedFcn = @commitPoints;
    rpmSensitivity.ValueChangedFcn = @commitPoints;
    % Place named controls directly; Children order is not a layout contract.
    preset.Layout.Row = 1; preset.Layout.Column = 2;
    duration.Layout.Row = 2; duration.Layout.Column = 2;
    tableLabel.Layout.Row = 3; tableLabel.Layout.Column = [1 2];
    pointTable.Layout.Row = 4; pointTable.Layout.Column = [1 2];
    addButton.Layout.Row = 5; addButton.Layout.Column = 1;
    deleteButton.Layout.Row = 5; deleteButton.Layout.Column = 2;
    pointTime.Layout.Row = 7; pointTime.Layout.Column = 1;
    throttle.Layout.Row = 7; throttle.Layout.Column = 2;
    soundComponent.Layout.Row = 8; soundComponent.Layout.Column = 2;
    referenceRPM.Layout.Row = 10; referenceRPM.Layout.Column = 1;
    idle.Layout.Row = 10; idle.Layout.Column = 2;
    shift.Layout.Row = 12; shift.Layout.Column = 1;
    ceiling.Layout.Row = 12; ceiling.Layout.Column = 2;
    gears.Layout.Row = 14; gears.Layout.Column = 1;
    initialGear.Layout.Row = 14; initialGear.Layout.Column = 2;
    initialRPM.Layout.Row = 16; initialRPM.Layout.Column = 1;
    volume.Layout.Row = 16; volume.Layout.Column = 2;
    engineStrength.Layout.Row = 18; engineStrength.Layout.Column = 1;
    whineStrength.Layout.Row = 18; whineStrength.Layout.Column = 2;
    rpmSensitivity.Layout.Row = 20; rpmSensitivity.Layout.Column = 1;
    transientWhine.Layout.Row=22;transientWhine.Layout.Column=1;
    spectralEvolution.Layout.Row=22;spectralEvolution.Layout.Column=2;
    footer = uigridlayout(sidebar,[4 2],'RowHeight',{24,30,30,24}, ...
        'Padding',[0 0 0 0],'RowSpacing',6);
    autoGenerate=uicheckbox(footer,'Text','Automatically generate after edits','Value',false, ...
        'Tag','AutomaticSimulationGeneration','ValueChangedFcn',@automaticChanged);
    autoGenerate.Layout.Row=1;autoGenerate.Layout.Column=[1 2];
    build = uibutton(footer,'Text','Generate simulation','ButtonPushedFcn',@generate,'Tag','BuildSimulation');
    build.Layout.Column = [1 2];
    build.Layout.Row=2;
    playButton = uibutton(footer,'Text','Play simulation','ButtonPushedFcn',@playSimulation,'Tag','PlaySimulation');
    stopButton = uibutton(footer,'Text','Stop','ButtonPushedFcn',@stopSimulation);
    playButton.Layout.Row=3;playButton.Layout.Column=1;
    stopButton.Layout.Row=3;stopButton.Layout.Column=2;
    resetOnStop=uicheckbox(footer,'Text','Reset on stop','Value',true, ...
        'Tag','ResetSimulationOnStop');
    resetOnStop.Layout.Row=4;resetOnStop.Layout.Column=[1 2];
    diagnosticsPanel=uipanel(sidebar,'BorderType','none','AutoResizeChildren','off');diagnosticsPanel.Layout.Row=3;
    diagnosticsHost=uigridlayout(diagnosticsPanel,[3 1],'RowHeight',{140,300,30},'RowSpacing',6,'Padding',[0 0 0 0]);

    views = uigridlayout(layout,[3 2],'ColumnWidth',{'1x','1x'}, ...
        'RowHeight',{'1x',66,'1x'});
    throttleAxes = uiaxes(views);
    throttleAxes.Layout.Row=1;
    throttleAxes.Layout.Column=1;
    progress = uigridlayout(views,[2 1],'RowHeight',{20,40},'Padding',[10 0 10 0]);
    progress.Layout.Row=2;
    progress.Layout.Column=1;
    scrubLabel=uilabel(progress,'Text','Preview time (s) — drag to seek');
    scrubLabel.Layout.Row=1;
    scrub=uislider(progress,'Limits',[0 12],'Value',0,'ValueChangedFcn',@scrubTo, ...
        'Tag','SimulationPlaybackProgress');
    scrub.Layout.Row=2;
    scrub.MajorTicks=0:2:12;scrub.MinorTicks=[];
    rpmAxes = uiaxes(views);
    rpmAxes.Layout.Row=3;
    rpmAxes.Layout.Column=1;
    enginePanel=uipanel(views,'BorderType','none','Tag','EngineMechanismPanel');
    enginePanel.Layout.Row=1;enginePanel.Layout.Column=2;
    intakePanel=uipanel(views,'BorderType','none','Tag','EngineIntakePanel');
    intakePanel.Layout.Row=3;intakePanel.Layout.Column=2;
    engineControls=uigridlayout(views,[1 1],'Padding',[4 0 4 0]);
    engineControls.Layout.Row=2;engineControls.Layout.Column=2;
    engineView=EngineMechanismView(enginePanel,intakePanel,engineControls);
    if nargin<6 || isempty(gaugeAxes)
        [gaugeAxes,speedGaugeAxes,fuelGaugeAxes,positionGaugeAxes]=createEngineGaugeCluster(diagnosticsHost);
    else
        speedGaugeAxes=uiaxes(gaugeAxes.Parent,'Tag','SpeedGauge');
        speedGaugeAxes.Layout.Row=gaugeAxes.Layout.Row;speedGaugeAxes.Layout.Column=2;
        fuelGaugeAxes=uiaxes(gaugeAxes.Parent,'Tag','FuelGauge');
        fuelGaugeAxes.Layout.Row=gaugeAxes.Layout.Row+1;fuelGaugeAxes.Layout.Column=[1 2];
        positionGaugeAxes=uiaxes(gaugeAxes.Parent,'Tag','PositionGauge');
        positionGaugeAxes.Layout.Row=gaugeAxes.Layout.Row+2;positionGaugeAxes.Layout.Column=[1 2];
    end
    throttleAxes.Tag = 'ThrottlePlot'; rpmAxes.Tag = 'RPMTimeline'; gaugeAxes.Tag = 'RPMGauge';
    bottom = uigridlayout(layout,[2 2],'ColumnWidth',{210,'1x'},'RowHeight',{32,38});
    bottom.Layout.Row = 2; bottom.Layout.Column = [1 2];
    helpMenu = uidropdown(bottom,'Items',{'Control help…'},'ValueChangedFcn',@helpChanged);
    message = uilabel(bottom,'Text','Review needed. Inspect the reconstruction, then use it to generate.','WordWrap','on', ...
        'Tag','SimulationStatus');
    helpText = uilabel(bottom,'WordWrap','on','Text','Choose a control here, or right-click it and select Explain.');
    helpText.Layout.Row = 2; helpText.Layout.Column = [1 2];
    points = [0 0; 1.2 .1; 6 .5; 12 .8];
    selected = 1;
    timeline = [];
    samples = [];
    sampleRate = [];
    audioTimelineOffset = 0;
    startupGaugeTime = [];
    startupGaugeRPM = [];
    player = [];
    playbackRevision=0;
    accepted = false;
    calibrationReport = [];
    appliedWhineReport=[];
    whineFigure=[];
    sourceCalibrationKey="";
    auxiliaryCache = [];
    presetRelease = true;
    fig = ancestor(parent,'figure');
    dragging = false;
    dragOriginal = [];
    previousMotion = [];
    previousUp = [];
    curve = [];
    selectionMarker = [];
    tailCurve = [];
    startupThrottleCurve = [];
    startupEndMarker = [];
    startupEndGuide = [];
    startupEndLabel = [];
    gaugeMirrors=gobjects(0);
    speedMirrors=gobjects(0);
    fuelMirrors=gobjects(0);
    positionMirrors=gobjects(0);
    distanceMiles=[];
    roadLengthMiles=50/5280;
    fuelPreview=[];
    speedPreviewTime=[];speedPreviewMPH=[];speedGaugeLimit=120;
    topics = {
        preset,'Preset','Startup plays the reconstructed cranking sound before idle. Idle holds released throttle. Challenger reference starts at 1500 RPM and follows four upshifts. Other named presets append pedal release and downshifts to idle, without shutdown. Editing a throttle point makes a custom scenario.'
        duration,'Duration','Length of your throttle input. Existing point times stay fixed. Extending holds the final throttle to a new endpoint; shortening removes later points and interpolates throttle at the new endpoint. Named presets still append a release to idle; custom inputs end at this duration.'
        referenceRPM,'Source RPM anchor','RPM of the reference point in the original recording, not the simulated starting or idle RPM. Editing this field selects a manual middle-of-selection anchor. Recording anchors can instead supply an approximate startup-tail RPM or full pull trajectory.'
        useSourceAnchors,'Recording RPM anchors','Use the supplied recording references: cammed idle about 800 RPM, settled R/T startup about 1500 RPM, or the first-pull four-shift trajectory. Other sources require a manual anchor. These references do not determine engine/whine classification.'
        sourceDetails,'RPM reference details','Explain the supplied recording anchors and list same-gear RPM hypotheses at 60, 80 and 90 mph. Gear and true RPM of the second sounds.mp3 clip remain unknown.'
        idle,'Idle RPM','Minimum simulated engine speed while the throttle is released.'
        shift,'Full-load shift RPM','Target for hard-throttle upshifts. Gentle driving shifts earlier, and the controller leaves room below the RPM ceiling.'
        ceiling,'RPM ceiling','The standard Hellcat ceiling is 6200 RPM. Higher custom values are allowed and show an extrapolation warning if reached.'
        gears,'Number of gears','Maximum available gear. Eight is the automatic Hellcat reference. Higher counts are allowed with a warning.'
        initialRPM,'Starting RPM','Engine RPM at the first instant of the scenario. Extended values are allowed up to your RPM ceiling.'
        initialGear,'Starting gear','Gear at the first instant of the scenario. Set 10 with at least ten available gears to inspect an extended scenario.'
        pointTime,'Point time','Move the selected throttle point in time. Points are sorted after moving. The first and last points stay at the scenario endpoints.'
        throttle,'Throttle','Set the selected point from released (0 percent) to fully pressed (100 percent). Intermediate values are interpolated. Intentionally setting the first point above zero omits startup; the square startup-end event is read-only.'
        scrub,'Preview time','Playback progress in seconds, including any startup sound before the throttle scenario. Drag to seek while playing, or choose where the next playback starts. The RPM gauge follows the selected audio time.'
        volume,'Volume','Playback peak level between zero and one.'
        engineStrength,'Engine strength','Relative level of tones assigned to the engine candidate group. One preserves the calibrated level; zero mutes that group.'
        whineStrength,'Whine strength','Relative level of tones assigned to the whine candidate group. One preserves the calibrated level; zero mutes that group.'
        rpmSensitivity,'RPM sensitivity','Adjust how engine and whine levels change with RPM. Pitch follows the Source RPM estimate separately.'
        transientWhine,'Transient whine','Strength of extra whine during throttle changes. Zero removes the transient contribution. This is an adjustable synthesis treatment, not measured supercharger telemetry.'
        includeUnassigned,'Include unassigned audio','Include the unassigned tones and residual texture in the All mix. Clear this to hear the engine and whine candidates together. Solo component choices are preserved.'
        downshiftWhine,'Downshift whine weight','Strength of the modeled whine during downshift transitions. Zero removes this added transition weight and larger values emphasize it.'
        spectralEvolution,'Spectral evolution','Let the source model spectral balance evolve with simulated RPM. Clear this to hold its spectral envelope while pitch and strength still follow the scenario.'
        textureEvolution,'Noise evolution','Blend residual noise spectra measured across the estimated source RPM range. Fresh random phases create the sound. Outside that range the nearest measured spectrum is held; source RPM is estimated, not telemetry.'
        unassignedStrength,'Unassigned strength','Independent level for unassigned tones and residual texture. One retains their base level; zero mutes them.'
        unassignedPitch,'Unassigned pitch response','Pitch response of unassigned tones only. One follows RPM, zero holds frequency, and intermediate values follow partially. Residual noise uses measured spectral evolution separately. This is an experimental control because the group mixes unknown sources.'
        unassignedRPM,'Unassigned RPM level','Independent amplitude exponent for the unassigned group. Zero adds no RPM level scaling; positive values grow with RPM and negative values soften it. Its own smoothed throttle response remains active.'
        diagnosticsButton,'First-clip diagnostics','After fitting, inspect short sections for low, whine-range and high-frequency level differences, spectral shape and ridge errors. Targets the first clip reconstruction only; signed level differences are simulated minus reference.'
        whineCompare,'Matched whine comparison','Compare reconstructed and simulated whine at the same estimated RPM and shifts. Tests order tracking, recovery of related tones, and the whine response around onset and shifts.'
        useWhineFit,'Use matched whine fit','Apply the selected whine changes to the matching first-pull source. Uncheck and regenerate for the previous sound.'
        dynamicWhine,'Dynamic whine','Model bypass opening, boost response and individual tone changes. Clear to hear the previous whine behavior. Estimated load is not measured boost.'
        detailWhine,'Mechanical detail','Add subtle crank-synchronous variation to dynamic whine. Resonance requires a repeated frequency peak across different speeds.'
        calibrateButton,'First-clip fit','Fit only sounds.mp3 from 0 to 3.2 seconds with a bounded engine/whine level search and an estimated four-shift profile. Applies to the Challenger reference test, not a validated general vehicle model.'
        soundComponent,'Sound component','Listen to all sound, engine candidates, whine candidates, or unassigned tones and residual noise. These groups are estimates from tone behavior, not confirmed physical sources. Changing this selection regenerates the simulation audio.'
        addButton,'Add point','Add a throttle point at the midpoint of the largest gap. Then edit the table row or drag its marker.'
        deleteButton,'Delete point','Delete the selected interior point. The two endpoints remain.'
        pointTable,'Throttle points','Edit time and throttle directly. Select a row to adjust that point using numeric fields. Throttle values range from zero to one.'
        build,'Generate simulation','Build audio once from the current reconstruction, throttle and sound settings. With Automatically generate after edits unchecked, batch your changes and click this once. Old playback is disabled after edits so it cannot be mistaken for the new settings.'
        playButton,'Play simulation','Play the generated artificial sound and animate the RPM gauge and current gear.'
        stopButton,'Stop','Stop playback. Reset on stop returns the preview and gauge to the beginning; unchecked retains the current preview position.'
        resetOnStop,'Reset on stop','When checked, pressing Stop resets Preview time to zero. Uncheck to retain the stopped position and resume from there. Changing this option does not regenerate audio.'
        autoGenerate,'Automatic generation','Off by default to conserve compute. When checked, committed throttle, preset and sound-control edits regenerate immediately. When unchecked, make several edits and click Generate simulation once; stale playback is disabled until generation completes.'
        throttleAxes,'Throttle plot','Drag a marker to edit time and throttle. Endpoint times stay fixed; interior markers stay between neighbors. Release to regenerate a custom scenario ending at your chosen duration. Only named presets append the dashed release-to-idle tail; there is no shutdown.'
        rpmAxes,'RPM timeline','Displays simulated RPM, including ratio-dependent drops during gear changes. Click a time to inspect the gauge.'
        gaugeAxes,'RPM gauge','The needle shows simulated RPM and the center number shows gear. Values reflect the simple simulation, not a vehicle measurement.'
        speedGaugeAxes,'Estimated MPH','Estimated road speed from the continuous vehicle state. Startup stays stationary, then automatic Drive creep is assumed without brakes. Non-startup scenarios initialize speed from RPM, gear and the shared axle/tire settings. Not measured telemetry.'
        startingFuel,'Starting fuel','Fuel at the start of each preview, up to 18.5 US gallons. Change it to try running out within a shorter preview. Fuel estimates update without regenerating audio.'
        fuelGaugeAxes,'Estimated fuel','Shows fuel remaining, trip MPG and the estimated empty time. Uses a simple fuel curve between light cruise and full power, with road speed estimated on a level dry strip.'
        positionGaugeAxes,'Predicted distance','Distance along the strip from the start of the preview. It accumulates from predicted MPH, including zero movement during startup. The road scale stays fixed for each generated preview.'
    };
    helpMenu.Items = [{'Control help…'};topics(:,2)];
    for i = 1:size(topics,1)
        component = topics{i,1};
        if isprop(component,'Tooltip'), component.Tooltip = topics{i,3}; end
        menu = uicontextmenu(ancestor(parent,'figure'));
        uimenu(menu,'Text',['Explain ' topics{i,2}], ...
            'MenuSelectedFcn',@(src,event) showTopic(topics{i,2}));
        component.ContextMenu = menu;
    end
    duration.ValueChangedFcn = @durationChanged;
    for component = [referenceRPM idle shift ceiling gears initialRPM initialGear]
        component.ValueChangedFcn = @commitPoints;
    end
    referenceRPM.ValueChangedFcn=@manualReferenceChanged;
    api = struct('setReviewed',@setReviewed,'close',@closeEditor,'stop',@stopPlayback, ...
        'align',@alignTimeViews, ...
        'applyCalibration',@calibrationReady,'getCalibration',@getCalibration, ...
        'snapshot',@snapshot,'restore',@restore,'diagnosticsHost',diagnosticsHost,'diagnosticsPanel',diagnosticsPanel, ...
        'diagnosticsGrid',sidebar,'diagnosticsRow',3,'gaugeAxes',gaugeAxes,'speedGaugeAxes',speedGaugeAxes,'fuelGaugeAxes',fuelGaugeAxes, ...
        'positionGaugeAxes',positionGaugeAxes, ...
        'setGaugeMirrors',@setGaugeMirrors,'mechanismView',engineView,'refreshInstruments',@refreshInstruments);
    redrawPoints();
    setReviewed(false);

    function labelAt(text,row,column)
        label = uilabel(settings,'Text',text);
        label.Layout.Row = row; label.Layout.Column = column;
    end

    function f = field(value,limits)
        f = uieditfield(settings,'numeric','Value',value,'Limits',limits);
    end

    function synchronizeSourceAnchor(force)
        data=getResult();
        if isempty(data) || ~isfield(data,'sourcePath'),return;end
        key=string(data.sourcePath)+"|"+string(mat2str(data.sourceBounds));
        if isfield(data,'sourceReference'),reference=data.sourceReference;
        else,reference=engineSourceReference(data.sourcePath,data.sourceBounds);end
        if useSourceAnchors.Value
            if (force || key~=sourceCalibrationKey) && reference.known
                referenceRPM.Value=reference.referenceRPM;
            end
            sourceNote.Text=char(reference.note);
        else
            sourceNote.Text=sprintf('Manual anchor: %.0f RPM at the middle of the selected recording. This is separate from simulated starting/idle RPM.',referenceRPM.Value);
        end
        sourceCalibrationKey=key;
    end

    function sourceAnchorChanged(varargin)
        synchronizeSourceAnchor(true);commitPoints();
    end

    function manualReferenceChanged(varargin)
        useSourceAnchors.Value=false;
        synchronizeSourceAnchor(false);commitPoints();
    end

    function showSourceDetails(varargin)
        target=getResult();
        if strcmp(preset.Value,'Challenger reference') && ~isempty(calibrationReport) && presetRelease
            target=calibrationReport.fittedResult;
        end
        showEngineRPMReference(target);
    end

    function setReviewed(value)
        cancelDrag();
        accepted = value;
        invalidate();
        build.Enable = 'on';
        if value
            synchronizeSourceAnchor(false);
            build.Text = 'Generate simulation';
            if autoGenerate.Value,generate();
            else,message.Text='Reconstruction ready. Edit the throttle, then click Generate simulation.';end
        else
            build.Text = 'Use current reconstruction and generate';
            message.Text = 'Review needed. Inspect the reconstruction and component assignments, then click Use current reconstruction and generate.';
        end
    end

    function invalidate(varargin)
        tasks.cancel('simulation');tasks.cancel('referenceFit');
        calibrateButton.Enable='on';
        useWhineFit.Enable=matlab.lang.OnOffSwitchState(matchesWhineSource(simulationSource(),appliedWhineReport));
        stopPlayback();
        samples = []; timeline = []; audioTimelineOffset = 0;
        engineView.clear();
        startupGaugeTime = []; startupGaugeRPM = [];
        cla(rpmAxes,'reset');rpmAxes.Tag='RPMTimeline';
        speedPreviewTime=[];speedPreviewMPH=[];speedGaugeLimit=120;
        fuelPreview=[];
        distanceMiles=[];roadLengthMiles=50/5280;
        title(rpmAxes,'RPM is calculated after source review');
        xlabel(rpmAxes,'Time (s)'); ylabel(rpmAxes,'Simulated RPM');
        drawGauge(0);
        if ~isempty(tailCurve) && isgraphics(tailCurve), delete(tailCurve); end
        tailCurve = [];
        scrub.Value = min(scrub.Value,duration.Value);
        setScrubLimits(duration.Value);
        playButton.Enable = 'off';
        if accepted, message.Text = 'Settings changed. Generate to update the simulation.'; end
    end

    function options = getOptions()
        options=struct;
        directReference=strcmp(preset.Value,'Challenger reference') && ...
            ~isempty(calibrationReport) && presetRelease;
        if directReference
            options=mergeSettings(options,calibrationReport.simulationOptions);
        end
        if ~isempty(calibrationReport) && ...
                (directReference || matchesCalibrationSource(getResult()))
            options=mergeSettings(options,calibrationReport.settings);
        end
        current = struct('duration',duration.Value,'idleRPM',idle.Value, ...
            'shiftRPM',shift.Value,'maxRPM',ceiling.Value,'gearCount',gears.Value, ...
            'referenceRPM',referenceRPM.Value,'initialRPM',initialRPM.Value,'initialGear',initialGear.Value, ...
            'presetRelease',presetRelease,'component',soundComponent.Value, ...
            'preset',preset.Value,'engineStrength',engineStrength.Value, ...
            'whineStrength',whineStrength.Value,'rpmSensitivity',rpmSensitivity.Value, ...
            'transientWhineStrength',transientWhine.Value,'spectralEvolution',double(spectralEvolution.Value), ...
            'includeUnassigned',includeUnassigned.Value,'downshiftWhineStrength',downshiftWhine.Value, ...
            'textureEvolution',textureEvolution.Value,'unassignedStrength',unassignedStrength.Value, ...
            'unassignedPitchSensitivity',unassignedPitch.Value,'unassignedRPMExponent',unassignedRPM.Value, ...
            'dynamicWhine',dynamicWhine.Value,'mechanicalDetail',detailWhine.Value, ...
            'useSourceCalibration',useSourceAnchors.Value);
        % Keep the edited first-pull comparison aligned with its existing
        % source RPM reference when the normal driving controls are defaults.
        if strcmp(current.preset,'Challenger reference') && presetRelease
            if current.shiftRPM==rpmDefaults.automaticShiftRPM
                current.shiftRPM=rpmDefaults.firstPullShiftRPM;
            end
            if current.maxRPM==rpmDefaults.hellcatMaxRPM
                current.maxRPM=rpmDefaults.firstPullMaxRPM;
            end
        end
        options=mergeSettings(options,current);
        if useWhineFit.Value && matchesWhineSource(simulationSource(),appliedWhineReport)
            options=mergeSettings(options,appliedWhineReport.settings);
            options.mechanicalDetail=detailWhine.Value;
        end
        if ~useSourceAnchors.Value
            fields={'sourceRPMTime','sourceRPMValues','sourceGearTime','sourceGearValues'};
            present=fields(isfield(options,fields));
            if ~isempty(present),options=rmfield(options,present);end
        end
        if ~presetRelease, options.preset = ''; end
    end

    function report=getCalibration()
        report=calibrationReport;
    end

    function state=snapshot()
        state=struct('points',points,'selected',selected,'presetRelease',presetRelease, ...
            'calibrationReport',calibrationReport);
        fields={preset,duration,referenceRPM,idle,shift,ceiling,gears,initialGear,initialRPM, ...
            volume,engineStrength,whineStrength,rpmSensitivity,transientWhine,spectralEvolution,soundComponent,resetOnStop, ...
            includeUnassigned,downshiftWhine,textureEvolution,unassignedStrength,unassignedPitch,unassignedRPM,autoGenerate,useSourceAnchors,startingFuel,dynamicWhine,detailWhine};
        state.values=cellfun(@(field)field.Value,fields,'UniformOutput',false);
    end

    function restore(state)
        stopPlayback();
        fields={preset,duration,referenceRPM,idle,shift,ceiling,gears,initialGear,initialRPM, ...
            volume,engineStrength,whineStrength,rpmSensitivity,transientWhine,spectralEvolution,soundComponent,resetOnStop, ...
            includeUnassigned,downshiftWhine,textureEvolution,unassignedStrength,unassignedPitch,unassignedRPM,autoGenerate,useSourceAnchors,startingFuel,dynamicWhine,detailWhine};
        if ~isstruct(state) || ~isfield(state,'points')
            error('The saved throttle editor state is incompatible with this version.');
        end
        if isfield(state,'values') && numel(state.values)<=numel(fields)
            for k=1:numel(state.values),fields{k}.Value=state.values{k};end
        elseif isfield(state,'controls')
            for k=1:numel(fields)
                tag=fields{k}.Tag;
                if ~isempty(tag) && isfield(state.controls,tag)
                    fields{k}.Value=state.controls.(tag);
                end
            end
        else
            error('The saved throttle editor controls are missing.');
        end
        points=state.points;selected=1;
        if isfield(state,'selected'),selected=state.selected;end
        presetRelease=state.presetRelease;
        if isfield(state,'calibrationReport'),calibrationReport=state.calibrationReport;end
        if ~isempty(calibrationReport) && (~isfield(calibrationReport,'sourceRPMMappingVersion') || ...
                ~strcmp(calibrationReport.sourceRPMMappingVersion,'rpm-harmonics-v2'))
            calibrationReport=[];
        end
        accepted=false;
        invalidate();redrawPoints();
        build.Text='Use current reconstruction and generate';
        message.Text='Throttle input restored. Review the reconstruction, then generate.';
    end

    function matches=matchesCalibrationSource(current)
        matches=false;
        if isempty(current) || isempty(calibrationReport) || ...
                ~isfield(calibrationReport,'fittedResult')
            return
        end
        fitted=calibrationReport.fittedResult;
        required={'sourcePath','sourceBounds','Fs'};
        if ~all(isfield(current,required)) || ~all(isfield(fitted,required))
            return
        end
        currentPath=replace(lower(string(current.sourcePath)),"\","/");
        fittedPath=replace(lower(string(fitted.sourcePath)),"\","/");
        currentBounds=current.sourceBounds(:);
        fittedBounds=fitted.sourceBounds(:);
        if numel(currentBounds)~=2 || numel(fittedBounds)~=2
            return
        end
        matches=currentPath==fittedPath && current.Fs==fitted.Fs && ...
            all(abs(currentBounds-fittedBounds)<=2/fitted.Fs);
        % Reassigning candidate tones changes the meaning of fitted group gains.
        for fieldName={'candidateGuides','componentGrouping'}
            name=fieldName{1};
            if isfield(current,name)~=isfield(fitted,name)
                matches=false;
            elseif isfield(current,name) && ~isequaln(current.(name),fitted.(name))
                matches=false;
            end
        end
        if isfield(current,'model') && isfield(fitted,'model') && ...
                isfield(current.model,'toneGroups') && isfield(fitted.model,'toneGroups')
            matches=matches && isequal(string(current.model.toneGroups),string(fitted.model.toneGroups));
        end
    end

    function combined=mergeSettings(combined,extra)
        names=fieldnames(extra);
        for k=1:numel(names),combined.(names{k})=extra.(names{k});end
    end

    function calibrateReference(varargin)
        stopPlayback();
        calibrateButton.Enable='off';
        message.Text='Fitting the first clip in the background...';
        path=fullfile(engineAudioFolder(),'sounds.mp3');
        fitOptions=struct;
        if ~isempty(calibrationReport),fitOptions.initialSettings=calibrationReport.settings;end
        tasks.run('referenceFit',@EngineWorkModel.calibration,{[],path,fitOptions}, ...
            @calibrationReady,@calibrationFailed);
    end

    function calibrationReady(output)
        calibrationReport=output;
        engineStrength.Value=calibrationReport.settings.engineStrength;
        whineStrength.Value=calibrationReport.settings.whineStrength;
        rpmSensitivity.Value=calibrationReport.settings.rpmSensitivity;
        referenceRPM.Value=calibrationReport.settings.referenceRPM;
        if isfield(calibrationReport.settings,'transientWhineStrength')
            transientWhine.Value=calibrationReport.settings.transientWhineStrength;
        end
        if isfield(calibrationReport.settings,'spectralEvolution')
            spectralEvolution.Value=logical(calibrationReport.settings.spectralEvolution);
        end
        for entry={ {unassignedStrength,'unassignedStrength'}, ...
                {unassignedPitch,'unassignedPitchSensitivity'},{unassignedRPM,'unassignedRPMExponent'} }
            pair=entry{1};
            if isfield(output.settings,pair{2}),pair{1}.Value=output.settings.(pair{2});end
        end
        shift.Value=calibrationReport.simulationOptions.shiftRPM;
        idle.Value=calibrationReport.simulationOptions.idleRPM;
        ceiling.Value=calibrationReport.simulationOptions.maxRPM;
        gears.Value=calibrationReport.simulationOptions.gearCount;
        initialRPM.Value=calibrationReport.simulationOptions.initialRPM;
        initialGear.Value=calibrationReport.simulationOptions.initialGear;
        soundComponent.Value='all';
        preset.Value='Challenger reference';
        calibrateButton.Enable='on';
        applyPreset();
        message.Text=sprintf('First-clip error %.2f to %.2f. Estimated shifts; audition required.', ...
            calibrationReport.baselineScore,calibrationReport.bestScore);
    end

    function calibrationFailed(err)
        if strcmp(err.identifier,'EngineTaskView:Cancelled')
            message.Text=err.message;
        else
            message.Text=['Reference fitting failed: ' err.message];
        end
        calibrateButton.Enable='on';
    end

    function compareWhine(varargin)
        whineCompare.Enable='off';
        tasks.run('whineComparison',@EngineWorkModel.whineComparison,{simulationSource()}, ...
            @whineComparisonReady,@whineComparisonFailed);
    end

    function whineComparisonReady(report)
        whineCompare.Enable='on';
        if isgraphics(whineFigure),close(whineFigure);end
        whineFigure=showEngineWhineComparison(report,@()applyWhineFit(report),@stopForWhine);
    end

    function whineComparisonFailed(err)
        whineCompare.Enable='on';
        message.Text=err.message;
    end

    function enabled=applyWhineFit(report)
        enabled=matchesWhineSource(simulationSource(),report);
        if ~enabled,return;end
        appliedWhineReport=report;
        dynamicWhine.Value=true;
        detailWhine.Value=~isfield(report.settings,'mechanicalDetail') || report.settings.mechanicalDetail;
        useWhineFit.Enable='on';
        useWhineFit.Value=true;
        commitPoints();
    end

    function matched=matchesWhineSource(source,report)
        matched=~isempty(report) && ~isempty(source) && ...
            strcmpi(source.sourcePath,report.sourceResult.sourcePath) && ...
            isequal(source.sourceBounds,report.sourceResult.sourceBounds) && ...
            isequal(source.componentGrouping,report.sourceResult.componentGrouping) && ...
            isequaln(source.tracks,report.sourceResult.tracks);
    end

    function stopForWhine()
        stopPlayback();
        stopComparison();
    end

    function source=simulationSource()
        source=getResult();
        if strcmp(preset.Value,'Challenger reference') && ~isempty(calibrationReport) && presetRelease
            source=calibrationReport.fittedResult;
        end
    end

    function viewFitDiagnostics(varargin)
        if isempty(calibrationReport)
            message.Text='Run Fit first-clip balance to build a section-by-section comparison.';
            return
        end
        showEngineCalibrationReport(calibrationReport,@()calibrationReady(calibrationReport));
    end

    function applyPreset(varargin)
        presetRelease = true;
        t = duration.Value;
        switch preset.Value
            case 'Slow acceleration'
                points = [0 0; .1*t .1; .5*t .5; t .8];
            case 'Flooring'
                points = [0 .05; .08*t 1; .9*t 1; t .1];
            case {'Startup','Idle'}
                if strcmp(preset.Value,'Startup'),duration.Value=4;else,duration.Value=12;end
                t=duration.Value;
                points = [0 0; t 0];
                initialRPM.Value = idle.Value;
                initialGear.Value = 1;
            case 'Challenger reference'
                duration.Value = 3.2;
                if ~isempty(calibrationReport)
                    duration.Value=calibrationReport.simulationOptions.duration;
                    initialRPM.Value=calibrationReport.simulationOptions.initialRPM;
                    initialGear.Value=calibrationReport.simulationOptions.initialGear;
                else
                    initialRPM.Value = rpmDefaults.firstPullInitialRPM;
                    initialGear.Value = 1;
                end
                recipe = simulateEngine('Challenger reference',getOptions());
                points = recipe.controlPoints;
            otherwise
                points = [0 .1; .15*t 1; .3*t .15; .5*t .9; .65*t .05; .85*t 1; t .2];
        end
        selected = 1; redrawPoints(); commitPoints();
    end

    function durationChanged(varargin)
        oldEnd = points(end,1);
        newEnd = duration.Value;
        if ~isfinite(newEnd) || newEnd<.2
            duration.Value = oldEnd;
            message.Text = 'Enter a finite duration of at least 0.2 seconds.';
            return
        end
        if newEnd>oldEnd
            % Retain the previous endpoint as an ordinary interior point.
            points(end+1,:) = [newEnd points(end,2)];
        elseif newEnd<oldEnd
            finalThrottle = interp1(points(:,1),points(:,2),newEnd,'linear');
            points = [points(points(:,1)<newEnd,:); newEnd finalThrottle];
        end
        redrawPoints(); commitPoints();
    end

    function redrawPoints()
        pointTable.Data = points;
        pointTime.Value = min(pointTime.Value,duration.Value);
        pointTime.Limits = [0 duration.Value];
        selected = max(1,min(selected,size(points,1)));
        pointTime.Value = points(selected,1);
        throttle.Value = 100*points(selected,2);
        endpoint = selected==1 || selected==size(points,1);
        pointTime.Editable = matlab.lang.OnOffSwitchState(~endpoint);
        deleteButton.Enable = matlab.lang.OnOffSwitchState(~endpoint);
        if isempty(curve) || ~isgraphics(curve)
            curve = plot(throttleAxes,points(:,1)+audioTimelineOffset,100*points(:,2),'-o', ...
                'ButtonDownFcn',@clickPoint,'Tag','ThrottleCurve');
            hold(throttleAxes,'on');
            selectionMarker = plot(throttleAxes,points(selected,1)+audioTimelineOffset,100*points(selected,2), ...
                'o','MarkerSize',10,'LineWidth',2,'ButtonDownFcn',@clickPoint);
            startupThrottleCurve=plot(throttleAxes,[NaN NaN],[0 0],'-','HitTest','off', ...
                'PickableParts','none','Tag','StartupThrottlePrefix');
            startupEndGuide=plot(throttleAxes,[NaN NaN],[0 105],'--', ...
                'Color',[.65 .5 .15],'HitTest','off','PickableParts','none', ...
                'Tag','StartupEndGuide');
            startupEndMarker=plot(throttleAxes,NaN,105,'s','LineStyle','none', ...
                'MarkerSize',8,'MarkerFaceColor',[.95 .75 .25], ...
                'Color',[.65 .5 .15],'HitTest','on','PickableParts','visible', ...
                'ButtonDownFcn',@startupEndpointInfo,'Tag','StartupEndMarker');
            startupEndLabel=text(throttleAxes,0,105,'Startup ends (locked)', ...
                'FontSize',9,'VerticalAlignment','middle','HitTest','off', ...
                'PickableParts','none','Visible','off','Tag','StartupEndLabel');
            hold(throttleAxes,'off');
            xlabel(throttleAxes,'Audio time (s)'); ylabel(throttleAxes,'Throttle (%)');
            title(throttleAxes,'Drag input markers; RPM is calculated');
            throttleAxes.ButtonDownFcn = @clickPoint;
            disableDefaultInteractivity(throttleAxes);
            throttleAxes.Toolbar.Visible = 'off';
        else
            curve.XData = points(:,1)+audioTimelineOffset; curve.YData = 100*points(:,2);
            selectionMarker.XData = points(selected,1)+audioTimelineOffset;
            selectionMarker.YData = 100*points(selected,2);
        end
        viewEnd = duration.Value;
        if ~isempty(timeline), viewEnd = playbackEnd(); end
        startupThrottleCurve.XData=[NaN NaN];
        startupEndMarker.XData=NaN;
        startupEndGuide.XData=[NaN NaN];
        startupEndLabel.Visible='off';
        if audioTimelineOffset>0
            startupThrottleCurve.XData=[0 audioTimelineOffset];
            startupEndMarker.XData=audioTimelineOffset;
            startupEndGuide.XData=[audioTimelineOffset audioTimelineOffset];
            startupEndLabel.Position=[audioTimelineOffset+.015*viewEnd 105 0];
            startupEndLabel.Visible='on';
        end
        xlim(throttleAxes,[0 viewEnd]); ylim(throttleAxes,[0 115]);
        throttleAxes.YTick=0:20:100;
        xlim(rpmAxes,[0 viewEnd]);
    end

    function startupEndpointInfo(varargin)
        message.Text = ['Startup ends here. This square is a read-only audio event; ' ...
            'edit the circular throttle points to its right. Setting the first throttle above zero intentionally omits startup.'];
    end

    function clickPoint(varargin)
        if ~strcmp(fig.SelectionType,'normal'), return; end
        p = throttleAxes.CurrentPoint;
        if p(1,1)<audioTimelineOffset || p(1,2)>100, return; end
        distance = hypot((points(:,1)-(p(1,1)-audioTimelineOffset))/duration.Value,points(:,2)-p(1,2)/100);
        [d,index] = min(distance);
        if d > .06, return; end
        selected = index; redrawPoints();
        dragging = true; dragOriginal = points;
        previousMotion = fig.WindowButtonMotionFcn;
        previousUp = fig.WindowButtonUpFcn;
        fig.WindowButtonMotionFcn = @dragPoint;
        fig.WindowButtonUpFcn = @releasePoint;
        stopPlayback();
    end

    function dragPoint(varargin)
        if ~dragging, return; end
        p = throttleAxes.CurrentPoint;
        if p(1,1)<audioTimelineOffset, return; end
        t = points(selected,1);
        if selected>1 && selected<size(points,1)
            spacing = timeTolerance();
            t = max(points(selected-1,1)+spacing, ...
                min(points(selected+1,1)-spacing,p(1,1)-audioTimelineOffset));
        end
        points(selected,:) = [t max(0,min(1,p(1,2)/100))];
        redrawPoints();
    end

    function releasePoint(varargin)
        if ~dragging, return; end
        dragPoint();
        changed = ~isequal(points,dragOriginal);
        restoreDragCallbacks();
        if changed
            presetRelease = false;
            commitPoints();
        end
    end

    function restoreDragCallbacks()
        dragging = false;
        if isvalid(fig)
            fig.WindowButtonMotionFcn = previousMotion;
            fig.WindowButtonUpFcn = previousUp;
        end
    end

    function cancelDrag()
        if dragging
            points = dragOriginal;
            restoreDragCallbacks(); redrawPoints();
        end
    end

    function spacing = timeTolerance()
        spacing = max(1e-9,32*eps(duration.Value));
    end

    function slidePoint(varargin)
        candidate = points;
        candidate(selected,:) = [pointTime.Value throttle.Value/100];
        commitCandidate(candidate,selected);
    end

    function addPoint(varargin)
        [width,gap] = max(diff(points(:,1)));
        if width <= 2*timeTolerance()
            message.Text = 'No room for another distinct time.'; return
        end
        t = mean(points(gap:gap+1,1));
        a = mean(points(gap:gap+1,2));
        points = [points(1:gap,:); t a; points(gap+1:end,:)];
        selected = gap+1; presetRelease = false; redrawPoints(); commitPoints();
    end

    function deletePoint(varargin)
        if selected>1 && selected<size(points,1)
            points(selected,:)=[]; selected=max(1,selected-1);
            presetRelease = false; redrawPoints(); commitPoints();
        else
            message.Text = 'Endpoints are required; edit their throttle instead.';
        end
    end

    function selectTable(~,event)
        if isempty(event.Indices), return; end
        selected=event.Indices(1,1); redrawPoints();
    end

    function editTable(~,event)
        % Build from validated state so a rejected edit cannot leak into the model.
        row = event.Indices(1); column = event.Indices(2);
        candidate = points;
        value = event.NewData;
        if ~(isnumeric(value) && isscalar(value) && isreal(value) && isfinite(value))
            message.Text = 'Enter a finite numeric time or throttle value.';
            redrawPoints(); return
        end
        candidate(row,column) = value;
        commitCandidate(candidate,row);
    end

    function commitCandidate(candidate,row)
        valid = isnumeric(candidate) && isreal(candidate) && all(isfinite(candidate(:))) ...
            && all(candidate(:,2)>=0 & candidate(:,2)<=1) ...
            && all(candidate(:,1)>=0 & candidate(:,1)<=duration.Value) ...
            && candidate(1,1)==0 && candidate(end,1)==duration.Value;
        if valid
            [candidate,order] = sortrows(candidate,1);
            valid = all(diff(candidate(:,1)) >= timeTolerance());
        end
        if ~valid
            message.Text = 'Edit reverted: unique times in [0, duration], fixed endpoint times, throttle in [0, 1].';
            redrawPoints(); return
        end
        points = candidate; selected = find(order==row,1);
        presetRelease = false;
        redrawPoints(); commitPoints();
    end

    function commitPoints(varargin)
        invalidate();
        if accepted && autoGenerate.Value,generate();
        elseif accepted,message.Text='Changes pending. Click Generate simulation to rebuild the audio.';end
    end

    function automaticChanged(varargin)
        if autoGenerate.Value && accepted,generate();end
    end

    function generate(varargin)
        if ~accepted
            if isempty(requestReview)
                message.Text = 'Review needed: check Reviewed in the reconstruction tab, then generate the simulation.';
            else
                try
                    requestReview();
                    if accepted && ~autoGenerate.Value,generate();end
                catch err
                    message.Text = ['Could not use the current reconstruction: ' err.message];
                end
            end
            return
        end
        stopPlayback();
        timeline=[];samples=[];audioTimelineOffset=0;
        startupGaugeTime=[];startupGaugeRPM=[];
        if ~isempty(tailCurve) && isgraphics(tailCurve),delete(tailCurve);end
        tailCurve=[];
        playButton.Enable='off';
        message.Text='Generating simulation in the background...';
        sourceModel=simulationSource();
        audioFolder=engineAudioFolder();
        tasks.run('simulation',@EngineWorkModel.generation, ...
            {sourceModel,points,getOptions(),audioFolder,auxiliaryCache}, ...
            @generationReady,@generationFailed);
    end

    function generationReady(output)
        generated=output.timeline;audio=output.audio;rate=output.fs;
        diagnostics=output.diagnostics;auxiliaryCache=output.auxiliarySounds;
        try
            timeline=generated; samples=audio;sampleRate=rate;audioTimelineOffset=0;
            if isfield(diagnostics,'timelineOffsetSeconds')
                audioTimelineOffset=diagnostics.timelineOffsetSeconds;
            elseif isfield(diagnostics,'startupDuration')
                audioTimelineOffset=diagnostics.startupDuration;
            end
            plot(rpmAxes,timeline.time,timeline.rpm);
            rpmAxes.ButtonDownFcn=@clickRPM;
            set(rpmAxes.Children,'HitTest','off');
            xlabel(rpmAxes,'Time (s)'); ylabel(rpmAxes,'Simulated RPM');
            title(rpmAxes,'RPM and automatic gear changes');
            xlim(rpmAxes,[0 timeline.time(end)]);
            disableDefaultInteractivity(rpmAxes);
            rpmAxes.Toolbar.Visible = 'off';
            scrub.Value = min(scrub.Value,timeline.time(end));
            setScrubLimits(timeline.time(end));
            if isfield(timeline,'tailStartIndex') && timeline.tailStartIndex<=numel(timeline.time)
                tail = max(1,timeline.tailStartIndex-1):numel(timeline.time);
                hold(throttleAxes,'on');
                tailCurve = plot(throttleAxes,timeline.time(tail)+audioTimelineOffset,100*timeline.throttle(tail), ...
                    '--','HitTest','off','PickableParts','none','Tag','CalculatedThrottleTail');
                hold(throttleAxes,'off');
            end
            redrawPoints();
            drawGauge(0);
            drawnow nocallbacks
            samples=audio; sampleRate=rate;
            if isfield(diagnostics,'timelineOffsetSeconds')
                audioTimelineOffset=diagnostics.timelineOffsetSeconds;
            elseif isfield(diagnostics,'startupDuration')
                audioTimelineOffset=diagnostics.startupDuration;
            end
            if isfield(diagnostics,'startupTime') && isfield(diagnostics,'startupRPM')
                startupGaugeTime=diagnostics.startupTime(:);
                startupGaugeRPM=diagnostics.startupRPM(:);
            elseif audioTimelineOffset>0
                startupGaugeTime=[0;audioTimelineOffset];
                startupGaugeRPM=[0;timeline.rpm(1)];
            end
            if audioTimelineOffset>0
                plot(rpmAxes,[startupGaugeTime;timeline.time(:)+audioTimelineOffset], ...
                    [startupGaugeRPM;timeline.rpm(:)]);
                set(rpmAxes.Children,'HitTest','off');
                xlabel(rpmAxes,'Audio time (s)'); ylabel(rpmAxes,'Simulated RPM');
                title(rpmAxes,'Startup and calculated engine RPM');
                xlim(rpmAxes,[0 playbackEnd()]);
            end
            setScrubLimits(playbackEnd());
            if audioTimelineOffset>0 && ~isempty(startupGaugeTime)
                engineClock=[startupGaugeTime(1:end-1);timeline.time(:)+audioTimelineOffset];
                engineRPM=[startupGaugeRPM(1:end-1);timeline.rpm(:)];
            else
                engineClock=timeline.time(:);engineRPM=timeline.rpm(:);
            end
            engineView.setTimeline(engineClock,engineRPM);
            [speedPreviewTime,speedPreviewMPH]=engineSpeedTimeline(timeline,audioTimelineOffset);
            distanceMiles=cumtrapz(speedPreviewTime,speedPreviewMPH)/3600;
            % Round up to a readable scale and keep it fixed while seeking.
            feet=max(50,distanceMiles(end)*5280);
            increment=10^floor(log10(feet))/2;
            roadLengthMiles=ceil(feet/increment)*increment/5280;
            fuelPreview=engineFuelTimeline(timeline,audioTimelineOffset,startingFuel.Value);
            speedGaugeLimit=max(120,20*ceil(max(speedPreviewMPH)/20));
            yyaxis(rpmAxes,'right');
            plot(rpmAxes,speedPreviewTime,speedPreviewMPH,'Color',[.2 .75 .45], ...
                'LineWidth',1.3,'HitTest','off','Tag','EstimatedMPHTrace');
            ylabel(rpmAxes,'Estimated speed (MPH)');ylim(rpmAxes,[0 max(5,1.1*max(speedPreviewMPH))]);
            rpmAxes.YAxis(2).Color=[.2 .75 .45];
            yyaxis(rpmAxes,'left');ylabel(rpmAxes,'Simulated RPM');
            title(rpmAxes,'Simulated RPM and estimated road speed');
            if ~isempty(tailCurve) && isgraphics(tailCurve)
                tailCurve.XData=timeline.time(tail)+audioTimelineOffset;
            end
            xlim(rpmAxes,[0 playbackEnd()]);
            xlabel(rpmAxes,'Audio time (s)');
            redrawPoints();
            alignTimeViews();
            drawGauge(0);
            playButton.Enable=matlab.lang.OnOffSwitchState(~isempty(samples));
            message.Text=char(timeline.warning);
            message.Tooltip=char(timeline.warning);
            if isempty(message.Text), message.Text='Simulation ready. RPM and load behavior are approximate.'; end
            synchronizeSourceAnchor(false);
            if strcmp(preset.Value,'Challenger reference') && ~isempty(calibrationReport) && presetRelease
                sourceNote.Text='Fitted first-Challenger reference trajectory; source RPM and shifts remain estimates.';
            end
            if isfield(diagnostics,'evolution') && diagnostics.evolution.used
                sourceRPM=diagnostics.evolution.sourcePitch*referenceRPM.Value;
                sourceNote.Text=sprintf('%s\nEstimated timbre coverage: %.0f–%.0f RPM. Outside this range, pitch continues but the nearest observed spectral profile is held.', ...
                    sourceNote.Text,min(sourceRPM),max(sourceRPM));
            end
        catch err
            generationFailed(err);
        end
        build.Enable='on';
    end

    function generationFailed(err)
        samples=[];playButton.Enable='off';build.Enable='on';
        if strcmp(err.identifier,'EngineTaskView:Cancelled')
            message.Text=err.message;
        else
            message.Text=['Simulation could not be generated: ' err.message];
        end
        drawGauge(0);
    end

    function clickRPM(varargin)
        p=rpmAxes.CurrentPoint;
        if isempty(timeline), return; end
        scrub.Value=max(0,min(playbackEnd(),p(1,1)));
        scrubTo();
    end

    function scrubTo(varargin)
        if isempty(timeline),return;end
        drawGauge(scrub.Value);
        if ~isempty(player) && isplaying(player)
            first=min(player.TotalSamples,max(1,1+round(scrub.Value*sampleRate)));
            onStop=player.StopFcn;player.StopFcn=[];
            stop(player);
            player.StopFcn=onStop;
            play(player,[first player.TotalSamples]);
        end
    end

    function setScrubLimits(last)
        scrub.Value=min(last,scrub.Value);
        scrub.Limits=[0 last];
        scrub.MajorTicks=linspace(0,last,5);
        scrub.MajorTickLabels=compose('%.1f',scrub.MajorTicks);
        scrub.MinorTicks=[];
    end

    function alignTimeViews(varargin)
        % Match plot data boxes and the slider track, not just their parents.
        if ~isgraphics(throttleAxes) || views.Position(3)<150,return;end
        skipDraw=~isempty(varargin) && isequal(varargin{1},true);
        if ~skipDraw,drawnow nocallbacks;end
        left=60;right=70;
        columnWidth=(views.Position(3)-sum(views.Padding([1 3]))-views.ColumnSpacing)/2;
        for axisHandle=[throttleAxes rpmAxes]
            position=axisHandle.InnerPosition;
            position(1)=left;position(3)=max(50,columnWidth-left-right);
            axisHandle.InnerPosition=position;
        end
        origin=getpixelposition(views,true);
        sliderPosition=getpixelposition(scrub,true);
        padding=progress.Padding;
        padding(1)=max(0,padding(1)+origin(1)+left-1-sliderPosition(1));
        padding(3)=max(0,padding(3)+sliderPosition(1)+sliderPosition(3)- ...
            (origin(1)+columnWidth-right-1));
        if any(abs(progress.Padding-padding)>.1),progress.Padding=padding;end
        if ~skipDraw,drawnow nocallbacks;end
        engineView.refresh();
    end

    function setGaugeMirrors(handles,varargin)
        gaugeMirrors=handles(:);
        if ~isempty(varargin),speedMirrors=varargin{1}(:);end
        if numel(varargin)>1,fuelMirrors=varargin{2}(:);end
        if numel(varargin)>2,positionMirrors=varargin{3}(:);end
        drawGauge(scrub.Value);
    end

    function refreshInstruments()
        drawGauge(scrub.Value,true);
    end

    function updateFuel(varargin)
        if ~isempty(timeline) && ~isempty(speedPreviewTime)
            fuelPreview=engineFuelTimeline(timeline,audioTimelineOffset,startingFuel.Value);
        end
        refreshInstruments();
    end

    function drawGauge(time,varargin)
        pedal=points(1,2);
        if isempty(timeline)
            rpm=idle.Value; gear=initialGear.Value;
        else
            if time<audioTimelineOffset && ~isempty(startupGaugeTime)
                rpm=interp1(startupGaugeTime,startupGaugeRPM,time,'linear','extrap');
                rpm=max(0,rpm); gear=1;
                pedal=0;
            else
                [~,index]=min(abs(timeline.time-max(0,time-audioTimelineOffset)));
                rpm=timeline.rpm(index); gear=timeline.gear(index);
                pedal=interp1(timeline.time,timeline.throttle, ...
                    max(timeline.time(1),min(timeline.time(end),time-audioTimelineOffset)),'linear');
            end
        end
        limit=max(rpmDefaults.hellcatMaxRPM,ceiling.Value);
        if isempty(timeline) && ~accepted
            caption='Review needed - idle preview';
        elseif isempty(timeline)
            caption='Idle preview - awaiting simulation';
        else
            caption='RPM × 1000';
        end
        for handle=[gaugeAxes;gaugeMirrors]'
            if isgraphics(handle),drawEngineGauge(handle,rpm,gear,limit,caption);end
        end
        mph=0;
        positionMiles=0;
        if numel(speedPreviewTime)>1
            query=max(speedPreviewTime(1),min(speedPreviewTime(end),time));
            mph=interp1(speedPreviewTime,speedPreviewMPH,query,'linear');
            if ~isempty(distanceMiles)
                positionMiles=interp1(speedPreviewTime,distanceMiles,query,'linear');
            end
        end
        drawEngineSpeedGauge([speedGaugeAxes;speedMirrors],mph,speedGaugeLimit);
        drawEnginePositionGauge([positionGaugeAxes;positionMirrors],positionMiles,roadLengthMiles);
        gallons=startingFuel.Value;
        detail='Trip MPG appears after generation';
        if ~isempty(fuelPreview)
            fuelTime=fuelPreview.time;
            cursor=min(max(time,fuelTime(1)),fuelTime(end));
            values=interp1(fuelTime,[fuelPreview.used fuelPreview.miles fuelPreview.gph],cursor);
            gallons=max(0,startingFuel.Value-values(1));
            detail=sprintf('%.1f gal/h',values(3));
            if values(1)>0 && values(2)>0
                detail=sprintf('%.1f trip MPG',values(2)/values(1));
            end
            if isfinite(fuelPreview.emptyTime)
                if cursor>=fuelPreview.emptyTime
                    detail=sprintf('Tank empty at %.1f s',fuelPreview.emptyTime);
                else
                    detail=sprintf('%s  |  Empty at %.1f s',detail,fuelPreview.emptyTime);
                end
            end
        end
        drawEngineFuelGauge([fuelGaugeAxes;fuelMirrors],gallons,rpmDefaults.fuelTankGallons,detail);
        if isempty(varargin),engineView.seek(time,rpm,pedal);end
    end

    function playSimulation(varargin)
        if isempty(samples) && accepted, generate(); end
        if isempty(samples), return; end
        stopPlayback();
        stopComparison();
        try
            audio=volume.Value*samples;
            player=audioplayer(audio,sampleRate);
            player.TimerPeriod=.05;
            revision=playbackRevision;
            player.TimerFcn=@(source,event)playbackTick(source,event,revision);
            player.StopFcn=@(source,event)playbackFinished(source,event,revision);
            spectrum=getappdata(ancestor(parent,'figure'),'EngineLiveSpectrum');
            if ~isempty(spectrum),spectrum.attach(player,audio,sampleRate,'Simulation');end
            first=min(player.TotalSamples,max(1,1+round(scrub.Value*sampleRate)));
            if first>=player.TotalSamples
                first=1;scrub.Value=0;
            end
            play(player,[first player.TotalSamples]);
        catch err
            stopPlayback();
            message.Text=['Audio playback could not start: ' err.message];
        end
    end

    function playbackTick(source,~,revision)
        if revision~=playbackRevision || isempty(timeline) || ...
                ~isplaying(source) || source.CurrentSample<=1,return;end
        t=min(playbackEnd(),(source.CurrentSample-1)/sampleRate);
        scrub.Value=t; drawGauge(t);
    end

    function playbackFinished(~,~,revision)
        if revision~=playbackRevision || isempty(timeline) || isempty(player),return;end
        scrub.Value=playbackEnd(); drawGauge(playbackEnd());
    end

    function closeEditor(varargin)
        tasks.cancel('simulation');tasks.cancel('referenceFit');
        tasks.cancel('whineComparison');
        if isgraphics(whineFigure),close(whineFigure);end
        cancelDrag(); stopPlayback();
        engineView.close();
    end

    function time = playbackEnd()
        if ~isempty(samples) && ~isempty(sampleRate)
            time=numel(samples)/sampleRate;
        else
            time=timeline.time(end)+audioTimelineOffset;
        end
    end

    function stopPlayback(varargin)
        playbackRevision=playbackRevision+1;
        if ~isempty(player),player.StopFcn=[];stop(player);player=[];end
    end

    function stopSimulation(varargin)
        stopPlayback();
        if resetOnStop.Value
            scrub.Value=0;
            drawGauge(0);
        end
    end

    function showTopic(topic)
        helpMenu.Value=topic; helpChanged();
    end

    function helpChanged(varargin)
        row=strcmp(topics(:,2),helpMenu.Value);
        if any(row), helpText.Text=topics{row,3};
        else, helpText.Text='Choose a control here, or right-click it and select Explain.'; end
    end
end
