function simulation = simulateEngine(controlPoints,options)
%SIMULATEENGINE Create an illustrative throttle, RPM and automatic-gear timeline.
% controlPoints is [seconds throttle] with throttle between zero and one.
% A preset name can be Slow acceleration, Flooring, or Up and down.
% This model provides editable sound controls, not calibrated vehicle dynamics.
% Road load assumes a level, dry strip with ideal traction. Grip and wheel
% slip are not modeled. The same road load applies during the coast.
% duration covers the editable drive. Named presets append pedal release and
% a coast through the lower gears to running idle; custom input ends as drawn.
    if nargin < 2, options = struct; end
    rpmDefaults=engineRPMDefaults;
    presetName = "";
    if ischar(controlPoints) || isstring(controlPoints)
        presetName = lower(string(controlPoints));
    elseif isfield(options,'preset')
        presetName = lower(string(options.preset));
    end
    isReference = presetName=="challenger reference";
    if isReference
        if ~isfield(options,'duration'), options.duration = rpmDefaults.firstPullDuration; end
        if ~isfield(options,'initialRPM'), options.initialRPM = rpmDefaults.firstPullInitialRPM; end
        if ~isfield(options,'shiftRPM'), options.shiftRPM = rpmDefaults.firstPullShiftRPM; end
        if ~isfield(options,'maxRPM'), options.maxRPM = rpmDefaults.firstPullMaxRPM; end
    end
    % 2023 Challenger SRT Hellcat with the optional 8HP90 and 2.62 axle.
    % https://s3.amazonaws.com/chryslermedia.iconicweb.com/mediasite/specs/2023_DG_Challenger_ChallengerSRT_SP.pdf
    defaults = struct('duration',10,'idleRPM',rpmDefaults.runningIdleRPM, ...
        'shiftRPM',rpmDefaults.automaticShiftRPM,'maxRPM',rpmDefaults.hellcatMaxRPM, ...
        'gearCount',8,'initialRPM',rpmDefaults.runningIdleRPM,'initialGear',1, ...
        'autoShift',true,'gearRatios',rpmDefaults.gearRatios, ...
        'finalDriveRatio',rpmDefaults.finalDriveRatio, ...
        'tireRevolutionsPerMile',rpmDefaults.tireRevolutionsPerMile, ...
        'creepSpeedMPH',rpmDefaults.creepSpeedMPH,'creepTimeSeconds',rpmDefaults.creepTimeSeconds, ...
        'stepSeconds',.01,'referenceRPM',rpmDefaults.manualReferenceRPM,'noiseLevel',1, ...
        'presetRelease',ischar(controlPoints) || isstring(controlPoints), ...
        'shiftFastSeconds',.18,'shiftSlowSeconds',.65, ...
        'shiftSlopeWindow',.4,'shiftSlopeLow',100,'shiftSlopeHigh',1200, ...
        'launchSlowBandRPM',400,'launchFastBandRPM',30);
    names = fieldnames(defaults);
    for k = 1:numel(names)
        if ~isfield(options,names{k}), options.(names{k}) = defaults.(names{k}); end
    end
    % These presets are direct listening comparisons and end at the selected
    % duration. Pedal-release coasting belongs to the driving presets only.
    if any(presetName==["startup","idle","challenger reference"])
        options.presetRelease = false;
    end
    validateattributes(options.duration,{'numeric'},{'scalar','real','finite','positive'});
    validateattributes(options.idleRPM,{'numeric'},{'scalar','real','finite','positive'});
    validateattributes(options.maxRPM,{'numeric'},{'scalar','real','finite','>',options.idleRPM});
    validateattributes(options.shiftRPM,{'numeric'},{'scalar','real','finite','>',options.idleRPM});
    validateattributes(options.gearCount,{'numeric'},{'scalar','integer','positive','finite'});
    validateattributes(options.initialGear,{'numeric'},{'scalar','integer','>=',1,'<=',options.gearCount});
    validateattributes(options.initialRPM,{'numeric'},{'scalar','real','finite','positive'});
    validateattributes(options.stepSeconds,{'numeric'},{'scalar','real','finite','positive'});
    validateattributes(options.shiftFastSeconds,{'numeric'},{'scalar','real','finite','positive'});
    validateattributes(options.shiftSlowSeconds,{'numeric'},{'scalar','real','finite','>=',options.shiftFastSeconds});
    validateattributes(options.shiftSlopeWindow,{'numeric'},{'scalar','real','finite','positive'});
    validateattributes(options.shiftSlopeLow,{'numeric'},{'scalar','real','finite','nonnegative'});
    validateattributes(options.shiftSlopeHigh,{'numeric'},{'scalar','real','finite','>',options.shiftSlopeLow});
    validateattributes(options.launchFastBandRPM,{'numeric'},{'scalar','real','finite','positive'});
    validateattributes(options.launchSlowBandRPM,{'numeric'},{'scalar','real','finite','>=',options.launchFastBandRPM});
    validateattributes(options.gearRatios,{'numeric'},{'vector','real','finite','positive'});
    validateattributes(options.finalDriveRatio,{'numeric'},{'scalar','real','finite','positive'});
    validateattributes(options.tireRevolutionsPerMile,{'numeric'},{'scalar','real','finite','positive'});
    validateattributes(options.creepSpeedMPH,{'numeric'},{'scalar','real','finite','nonnegative'});
    validateattributes(options.creepTimeSeconds,{'numeric'},{'scalar','real','finite','positive'});
    wheelRadius=1609.344/(2*pi*options.tireRevolutionsPerMile);
    options.rollingRadiusMetres=wheelRadius;
    ratios = options.gearRatios(:);
    if any(diff(ratios)>=0), error('Gear ratios must decrease with each gear.'); end
    while numel(ratios) < options.gearCount
        ratios(end+1) = .82*ratios(end); %#ok<AGROW>
    end
    ratios = ratios(1:options.gearCount);
    if ischar(controlPoints) || isstring(controlPoints)
        fractions = [0;.1;.35;.6;.8;1];
        switch lower(string(controlPoints))
            case "slow acceleration"
                throttle = [.15;.2;.35;.45;.55;.65];
            case "flooring"
                throttle = [.1;1;1;1;1;1];
            case "up and down"
                throttle = [.15;1;.2;.95;.1;.65];
            case {"startup","idle"}
                throttle = zeros(6,1);
            case "challenger reference"
                throttle = [.6;1;1;1;1;1];
            otherwise
                error('Unknown throttle preset.');
        end
        controlPoints = [fractions*options.duration,throttle];
    end
    validateattributes(controlPoints,{'numeric'},{'2d','ncols',2,'finite','real','nonempty'});
    if size(controlPoints,1)<2 || any(diff(controlPoints(:,1))<=0) || ...
            controlPoints(1,1)~=0 || controlPoints(end,1)<options.duration || ...
            any(controlPoints(:,2)<0 | controlPoints(:,2)>1)
        error('Throttle points must cover zero through duration with increasing times and values from zero to one.');
    end
    % Keep integration stable even when callers request a coarse sample grid.
    step = min(options.stepSeconds,.01);
    inputTime = linspace(0,options.duration,max(2,ceil(options.duration/step)+1))';
    time = inputTime;
    inputEndIndex = numel(inputTime);
    throttle = interp1(controlPoints(:,1),controlPoints(:,2),time,'linear');
    rpm = zeros(size(time));
    gear = zeros(size(time));
    shiftGain = ones(size(time));
    rpm(1) = min(options.maxRPM,max(options.idleRPM,options.initialRPM));
    gear(1) = options.initialGear;
    shiftFinish = -Inf;
    nextShift = 0;
    shiftFrom = rpm(1);
    shiftDuration = .18;
    shiftingSamples=false(size(time));
    shiftEvents=zeros(0,5);
    coupledHistory=zeros(size(time));
    launchBand=zeros(size(time));launchSlope=0;
    vehicleSpeed = zeros(size(time));
    vehicleSpeed(1) = rpm(1)*2*pi/60*wheelRadius/(ratios(gear(1))*options.finalDriveRatio);
    if throttle(1)==0
        % The converter can slip at rest while the engine runs at idle.
        vehicleSpeed(1) = 0;
    end
    pendingGear = gear(1);
    coupledHistory(1)=vehicleSpeed(1)/wheelRadius*(ratios(gear(1))*options.finalDriveRatio)*60/(2*pi);
    launchBand(1)=options.launchSlowBandRPM;
    pendingSince = 0;
    % Fit only the high-load, high-RPM portion to Dodge's net torque anchors:
    % 889 Nm at 4800 RPM and 535 kW (about 852 Nm) at 6000 RPM.
    torqueRPM = [0 3300 4800 6000 6200]/rpmDefaults.hellcatMaxRPM;
    fullLoadTorque = griddedInterpolant(torqueRPM,[0 740 889 852 820],'linear','nearest');
    limiterReserve = min(100,.15*(options.maxRPM-options.idleRPM));
    performanceTarget = min(options.shiftRPM,options.maxRPM-limiterReserve);
    for k = 2:numel(time)
        dt = time(k)-time(k-1);
        gear(k) = gear(k-1);
        % Shaft torque balances engine losses and reflected road load. The
        % broad torque peak falls toward redline, while pumping/friction and
        % aero drag rise with speed. Taller gears reflect more vehicle inertia.
        % Illustrative coefficients only; physical structure follows:
        % https://www.mathworks.com/help/simulink/slref/modeling-an-automatic-transmission-controller.html
        ratio = ratios(gear(k))*options.finalDriveRatio;
        % Vehicle speed is a continuous state through shifts. Shaft RPM
        % approaches the new ratio while the clutch/torque converter settles.
        roadSpeed = vehicleSpeed(k-1);
        acceleration = longitudinalAcceleration(roadSpeed,rpm(k-1),throttle(k), ...
            ratio,options,fullLoadTorque,shiftGain(k-1));
        acceleration=creepAcceleration(acceleration,roadSpeed,gear(k),rpm(k-1),options);
        vehicleSpeed(k) = max(0,roadSpeed+dt*acceleration);
        coupledRPM = vehicleSpeed(k)/wheelRadius*ratio*60/(2*pi);
        if coupledRPM>options.maxRPM
            vehicleSpeed(k) = options.maxRPM*2*pi/60*wheelRadius/ratio;
            coupledRPM = options.maxRPM;
        end
        coupledHistory(k)=coupledRPM;
        % The converter/idle floor should not introduce a corner at 800 RPM.
        % Estimate launch rate strictly from previous, non-shifting samples.
        if k>2 && ~shiftingSamples(k-1) && ~shiftingSamples(k-2) && gear(k-1)==gear(k-2)
            priorRate=(coupledHistory(k-1)-coupledHistory(k-2))/(time(k-1)-time(k-2));
            launchSlope=launchSlope+(1-exp(-dt/.15))*(priorRate-launchSlope);
        end
        urgency=min(1,max(0,(abs(launchSlope)-options.shiftSlopeLow)/ ...
            (options.shiftSlopeHigh-options.shiftSlopeLow)));
        launchBand(k)=options.launchSlowBandRPM- ...
            (options.launchSlowBandRPM-options.launchFastBandRPM)*smoothStep(urgency);
        delta=coupledRPM-options.idleRPM;
        if delta<=-launchBand(k)
            rpm(k)=options.idleRPM;
        elseif delta<launchBand(k)
            rpm(k)=options.idleRPM+(delta+launchBand(k))^2/(4*launchBand(k));
        else
            rpm(k)=coupledRPM;
        end
        if gear(k)==1 && coupledRPM<options.idleRPM
            rpm(k)=options.idleRPM+(rpm(k)-options.idleRPM)*smoothStep(min(1,throttle(k)/.08));
        end
        if shiftFinish > -Inf
            shiftingSamples(k)=true;
            fraction = min(1,max(0,1-(shiftFinish-time(k))/shiftDuration));
            blend = smoothStep(fraction);
            rpm(k) = (1-blend)*shiftFrom+blend*rpm(k);
            shiftGain(k) = 1-.55*sin(pi*fraction)^2;
            if fraction>=1, shiftFinish = -Inf; end
        elseif options.autoShift && time(k)>=nextShift && time(k)<=options.duration
            % A load-dependent map shifts early under a light pedal and
            % retains the performance shift point at full pedal. Separate
            % downshift thresholds, confirmation, and dwell prevent hunting.
            % https://www.mathworks.com/help/simulink/slref/modeling-an-automatic-transmission-controller.html
            performance = smoothStep(min(1,max(0,(throttle(k)-.35)/.65)));
            cruiseThreshold = min(performanceTarget,2300+1200*throttle(k));
            shiftThreshold = cruiseThreshold+(performanceTarget-cruiseThreshold)*performance;
            confirmation = .18-.14*performance;
            predictedRPM = rpm(k)+max(0,launchSlope)*confirmation*performance;
            nextGear = gear(k);
            if predictedRPM>=shiftThreshold && gear(k)<options.gearCount && throttle(k)>.04
                nextGear = gear(k)+1;
            elseif gear(k)>1
                lowerGears = ratios(1:gear(k)-1);
                landingRPM = coupledRPM*lowerGears/ratios(gear(k));
                kickdown = [];
                if throttle(k)>=.75 && coupledRPM<.72*shiftThreshold
                    kickdown=find(landingRPM<=.88*performanceTarget,1,'first');
                end
                downThreshold = options.idleRPM+350+1500*performance;
                if ~isempty(kickdown)
                    nextGear = kickdown;
                elseif coupledRPM<downThreshold && landingRPM(end)<.88*shiftThreshold
                    nextGear = gear(k)-1;
                end
            end
            if nextGear~=pendingGear
                pendingGear = nextGear;
                pendingSince = time(k);
            end
            atLimit = nextGear>gear(k) && rpm(k)>=options.maxRPM-limiterReserve/2;
            if nextGear~=gear(k) && (time(k)-pendingSince>=confirmation || atLimit)
                % Use only completed, non-shifting samples from this gear.
                % Freeze duration before the new ratio can affect the slope.
                slope=leftRPMSlope(time,rpm,gear,shiftingSamples,k,options.shiftSlopeWindow);
                shiftDuration=durationFromSlope(slope,options);
                shiftEvents(end+1,:)=[time(k),gear(k),nextGear,slope,shiftDuration]; %#ok<AGROW>
                shiftFrom = rpm(k);
                gear(k) = nextGear;
                shiftingSamples(k)=true;
                shiftFinish = time(k)+shiftDuration;
                nextShift = shiftFinish+1-.75*performance;
                pendingGear = nextGear;
                pendingSince = nextShift;
            end
        end
        rpm(k) = min(options.maxRPM,max(options.idleRPM,rpm(k)));
    end
    % Explicit envelopes cover only the editable drive and seed the tail.
    hasRPMOverride = isfield(options,'rpmPoints') && ~isempty(options.rpmPoints);
    hasGearOverride = isfield(options,'gearPoints') && ~isempty(options.gearPoints);
    if hasRPMOverride
        rpm(1:inputEndIndex) = envelope(options.rpmPoints,inputTime,'linear');
        if any(rpm(1:inputEndIndex)<0), error('Explicit RPM must be nonnegative.'); end
    end
    if hasGearOverride
        gear(1:inputEndIndex) = round(envelope(options.gearPoints,inputTime,'previous'));
        if any(gear(1:inputEndIndex)<1), error('Explicit gears must be positive.'); end
    end
    if hasRPMOverride || hasGearOverride, shiftGain(:) = 1; end
    if isReference && ~hasRPMOverride && ~hasGearOverride
        [rpm,gear,shiftGain,options] = referenceProfile(inputTime,ratios,options);
    end
    if hasRPMOverride || hasGearOverride || isReference,shiftEvents=zeros(0,5);end
    if hasRPMOverride || hasGearOverride || isReference
        % Explicit envelopes and the edited reference are author-controlled,
        % so their implied speed need not obey the generic dynamics.
        expandedRatios = ratios;
        while numel(expandedRatios)<max(gear)
            expandedRatios(end+1) = .82*expandedRatios(end); %#ok<AGROW>
        end
        vehicleSpeed = rpm*2*pi/60*wheelRadius./(expandedRatios(gear)*options.finalDriveRatio);
        changing=[false;diff(gear)~=0] | shiftGain<.999;
        valid=~movmax(changing,3);
        if sum(valid)>1
            vehicleSpeed=interp1(time(valid),vehicleSpeed(valid),time,'linear','extrap');
            vehicleSpeed=max(0,vehicleSpeed);
        end
    end
    releaseEndTime = options.duration;
    coastCompleted = true;
    if options.presetRelease
        [tailTime,tailThrottle,tailRPM,tailGear,tailGain,tailSpeed,coastCompleted,tailEvents] = coastTail( ...
            throttle(end),rpm(end),gear(end),shiftGain(end),ratios,options,step,vehicleSpeed(end),fullLoadTorque);
        tailEvents(:,1)=tailEvents(:,1)+options.duration;
        shiftEvents=[shiftEvents;tailEvents];
        time = [time; options.duration+tailTime];
        throttle = [throttle; tailThrottle];
        rpm = [rpm; tailRPM];
        gear = [gear; tailGear];
        shiftGain = [shiftGain; tailGain];
        vehicleSpeed = [vehicleSpeed;tailSpeed];
        releaseEndTime = options.duration+.35;
    end
    endTime = time(end);
    % Retained compatibility fields: no shutdown is performed on pedal lift.
    shutdownStartTime = NaN;
    shutdownEndTime = NaN;
    options.coastDuration = endTime-options.duration;
    options.coastTruncated = ~coastCompleted;
    messages = strings(0,1);
    if ~coastCompleted
        messages(end+1) = "Coasting reached the 180-second preview limit before first-gear idle; no extra braking was applied.";
    end
    warningRPM=rpmDefaults.hellcatMaxRPM;
    if isReference,warningRPM=rpmDefaults.firstPullMaxRPM;end
    if any(rpm>warningRPM)
        messages(end+1)=sprintf('RPM exceeds the %d RPM reference range; sound is extrapolated.',warningRPM);
    end
    if any(gear>8), messages(end+1) = "Gear exceeds the eight-speed reference; extra ratios are illustrative."; end
    simulation = struct('time',time,'throttle',throttle,'rpm',rpm,'gear',gear, ...
        'shiftGain',shiftGain,'controlPoints',controlPoints,'warning',strjoin(messages,' '), ...
        'options',options,'gearRatios',ratios, ...
        'inputDuration',options.duration,'releaseStartTime',options.duration, ...
        'releaseEndTime',releaseEndTime,'shutdownStartTime',shutdownStartTime, ...
        'shutdownEndTime',shutdownEndTime,'endTime',endTime, ...
        'inputEndIndex',inputEndIndex,'tailStartIndex',inputEndIndex+1, ...
        'startupEligible',throttle(1)==0,'preset',presetName,'vehicleSpeed',vehicleSpeed, ...
        'speedUnits','m/s','speedSource','Illustrative driveline / creep model, not telemetry', ...
        'driveLaunchTransitionBand',launchBand, ...
        'shiftEvents',array2table(shiftEvents,'VariableNames', ...
        {'StartTime','FromGear','ToGear','PriorRPMSlope','Duration'}));
end

function [rpm,gear,gain,options] = referenceProfile(time,ratios,options)
    % A separate demonstration profile allows matching an edited reference
    % clip without treating its compressed shift timing as vehicle dynamics.
    if ~isfield(options,'referenceShiftTimes')
        defaults=engineRPMDefaults;
        options.referenceShiftTimes = options.duration*defaults.firstPullShiftTimes/defaults.firstPullDuration;
        options.referenceTimingEstimated = true;
    end
    shifts = options.referenceShiftTimes(:);
    if numel(shifts)~=4 || any(~isfinite(shifts)) || ...
            any(diff(shifts)<=.12) || shifts(1)<=0 || shifts(end)>=options.duration
        error('Reference profile needs four increasing shift times within the drive duration.');
    end
    if numel(ratios)<5, error('Challenger reference requires at least five gears.'); end
    options.referenceProfile = 'Illustrative four-shift timing profile; not calibrated vehicle dynamics';
    rpm = zeros(size(time)); gear = ones(size(time)); gain = ones(size(time));
    duration = min(.12,min(diff([0;shifts;options.duration]))/3);
    previousTime = 0;
    previousRPM = options.initialRPM;
    for g = 1:5
        if g<=4, finishTime = shifts(g); else, finishTime = options.duration; end
        active = time>=previousTime & time<=finishTime;
        progress = (time(active)-previousTime)/max(eps,finishTime-previousTime);
        % Concave rise gives progressively more resistance near the peak.
        rise = (1-exp(-1.2*progress))/(1-exp(-1.2));
        peak = min(options.maxRPM,options.shiftRPM);
        rpm(active) = previousRPM+(peak-previousRPM)*rise;
        gear(active) = g;
        if g<=4
            landing = peak*ratios(g+1)/ratios(g);
            shifting = time>=finishTime & time<finishTime+duration;
            fraction = (time(shifting)-finishTime)/duration;
            rpm(shifting) = peak+(landing-peak)*smoothStep(fraction);
            gain(shifting) = 1-.55*sin(pi*fraction).^2;
            gear(shifting) = g+1;
            previousTime = finishTime+duration;
            previousRPM = landing;
        end
    end
end

function [time,throttle,rpm,gear,gain,vehicleSpeed,completed,events] = coastTail(lastThrottle,lastRPM,lastGear,lastGain,ratios,options,step,lastVehicleSpeed,fullLoadTorque)
    % Use road speed as the continuous state, so each downshift can raise
    % engine speed slightly while the vehicle keeps slowing. The smooth
    % speed-dependent overrun resistance avoids a forced final RPM cliff.
    wheelRadius=options.rollingRadiusMetres;
    while numel(ratios)<lastGear
        ratios(end+1) = .82*ratios(end); %#ok<AGROW>
    end
    count = ceil(180/step);
    completed = false;
    time = (1:count)'*step;
    throttle = zeros(count,1);
    rpm = zeros(count,1);
    gear = zeros(count,1);
    gain = ones(count,1);
    vehicleSpeed = zeros(count,1);
    speed = lastVehicleSpeed;
    currentGear = lastGear;
    shiftStart = -Inf;
    shiftRPM = lastRPM;
    shiftDuration=options.shiftSlowSeconds;
    shiftingSamples=false(size(time));
    events=zeros(0,5);
    nextShift = .4;
    for k = 1:count
        elapsed = time(k);
        pedal = lastThrottle*(1-smoothStep(min(1,elapsed/.35)));
        throttle(k) = pedal;
        % Use the same shaft torque, engine losses, road load, and reflected
        % inertia as the editable drive. Pedal release does not add a brake.
        engineRPM = lastRPM;
        transmitted = lastGain;
        if k>1, engineRPM = rpm(k-1); transmitted = gain(k-1); end
        ratio = ratios(currentGear)*options.finalDriveRatio;
        acceleration = longitudinalAcceleration(speed,engineRPM,pedal,ratio,options,fullLoadTorque,transmitted);
        acceleration=creepAcceleration(acceleration,speed,currentGear,engineRPM,options);
        speed = max(0,speed+step*acceleration);
        vehicleSpeed(k) = speed;
        coupledRPM = speed/wheelRadius*(ratios(currentGear)*options.finalDriveRatio)*60/(2*pi);
        if coupledRPM>options.maxRPM && lastRPM<=options.maxRPM
            speed = options.maxRPM*2*pi/60*wheelRadius/(ratios(currentGear)*options.finalDriveRatio);
            vehicleSpeed(k) = speed;
            coupledRPM = options.maxRPM;
        end
        if currentGear>1 && coupledRPM<=options.idleRPM+350 && ...
                elapsed>=nextShift
            historyTime=[0;time(1:k-1)];
            historyRPM=[lastRPM;rpm(1:k-1)];
            historyGear=[lastGear;gear(1:k-1)];
            historyShifting=[true;shiftingSamples(1:k-1)];
            slope=leftRPMSlope([historyTime;elapsed],[historyRPM;0], ...
                [historyGear;currentGear],[historyShifting;false],k+1,options.shiftSlopeWindow);
            shiftDuration=durationFromSlope(slope,options);
            events(end+1,:)=[elapsed,currentGear,currentGear-1,slope,shiftDuration]; %#ok<AGROW>
            shiftRPM = max(options.idleRPM,coupledRPM);
            currentGear = currentGear-1;
            shiftStart = elapsed;
            nextShift = elapsed+shiftDuration+.25;
            coupledRPM = speed/wheelRadius*(ratios(currentGear)*options.finalDriveRatio)*60/(2*pi);
        end
        if elapsed-shiftStart<shiftDuration
            shiftingSamples(k)=true;
            fraction = max(0,(elapsed-shiftStart)/shiftDuration);
            rpm(k) = (1-smoothStep(fraction))*shiftRPM+ ...
                smoothStep(fraction)*max(options.idleRPM,coupledRPM);
            gain(k) = 1-.2*sin(pi*fraction)^2;
        else
            rpm(k) = max(options.idleRPM,coupledRPM);
        end
        % A drive can end midway through a ratio transition. Preserve its
        % displayed shaft RPM while settling onto the continuous road state.
        easeDuration = .18;
        if lastRPM<options.idleRPM, easeDuration = .35; end
        if elapsed<easeDuration
            shiftingSamples(k)=true;
            rpm(k) = lastRPM+(rpm(k)-lastRPM)*smoothStep(elapsed/easeDuration);
        end
        gain(k) = min(gain(k),lastGain+(1-lastGain)*smoothStep(min(1,elapsed/.18)));
        gear(k) = currentGear;
        if currentGear==1 && coupledRPM<=options.idleRPM && elapsed>.35 && ...
                abs(speed-options.creepSpeedMPH*.44704)<.03 && ...
                elapsed-shiftStart>=shiftDuration
            time = time(1:k); throttle = throttle(1:k);
            rpm = rpm(1:k); gear = gear(1:k); gain = gain(1:k);
            vehicleSpeed = vehicleSpeed(1:k);
            completed = true;
            break
        end
    end
end

function acceleration = longitudinalAcceleration(speed,rpm,pedal,ratio,options,fullLoadTorque,transmitted)
    rpmFraction=max(0,rpm/options.maxRPM);
    torqueShape=(.68+.32*exp(-((rpmFraction-.57)/.30)^2))* ...
        max(.35,1-.28*rpmFraction^4);
    loss=28+42*rpmFraction+88*rpmFraction^2+100*(1-pedal)*rpmFraction;
    netTorque=850*pedal^1.15*torqueShape-loss;
    % Blend into the published net-torque curve under load. A fixed .85
    % driveline efficiency approximates the wheel torque under full boost.
    load=smoothStep(min(1,max(0,(pedal-.45)/.55)));
    revs=smoothStep(min(1,max(0,(rpmFraction-.40)/.36)));
    boostBlend=load*revs;
    netTorque=netTorque+boostBlend*(.85*fullLoadTorque(rpmFraction)-netTorque);
    netTorque=netTorque-(1-transmitted)*max(0,netTorque);
    wheelRadius=options.rollingRadiusMetres;
    % Effective quadratic road load fitted for near 199 mph in seventh.
    roadForce=140+.57*speed^2;
    effectiveMass=2100+.35*(ratio/wheelRadius)^2;
    acceleration=(netTorque*ratio/wheelRadius-roadForce)/effectiveMass;
end

function slope=leftRPMSlope(time,rpm,gear,excluded,index,window)
    % Causal least-squares slope: no current/future or previous-shift samples.
    first=find(time(1:index-1)>=time(index)-window,1);
    slope=0;
    if isempty(first),return;end
    prior=(first:index-1)';
    prior=prior(~excluded(prior) & gear(prior)==gear(index-1));
    if numel(prior)<2,return;end
    t=time(prior)-mean(time(prior));
    values=rpm(prior)-mean(rpm(prior));
    slope=dot(t,values)/max(dot(t,t),eps);
end

function duration=durationFromSlope(slope,options)
    rate=min(1,max(0,(abs(slope)-options.shiftSlopeLow)/ ...
        (options.shiftSlopeHigh-options.shiftSlopeLow)));
    duration=options.shiftSlowSeconds-(options.shiftSlowSeconds-options.shiftFastSeconds)*smoothStep(rate);
end

function acceleration=creepAcceleration(acceleration,speed,gear,rpm,options)
    % Illustrative automatic-Drive creep, without a brake or parking model.
    if gear~=1 || options.creepSpeedMPH<=0,return;end
    target=options.creepSpeedMPH*.44704;
    idle=1-smoothStep(min(1,max(0,(rpm-options.idleRPM-150)/450)));
    slow=smoothStep(min(1,max(0,(1.5*target-speed)/(.5*target))));
    weight=idle*slow;
    requested=(target-speed)/options.creepTimeSeconds;
    acceleration=acceleration+weight*(max(acceleration,requested)-acceleration);
end

function value = smoothStep(value)
    value = value.^2.*(3-2*value);
end

function values = envelope(points,time,method)
    validateattributes(points,{'numeric'},{'2d','ncols',2,'real','finite'});
    if size(points,1)<2 || any(diff(points(:,1))<=0) || points(1,1)>0 || points(end,1)<time(end)
        error('Override points must cover the simulation with increasing times.');
    end
    values = interp1(points(:,1),points(:,2),time,method);
end
