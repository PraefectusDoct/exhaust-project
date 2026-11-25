function fuel=engineFuelTimeline(simulation,startupSeconds,startingGallons)
%ENGINEFUELTIMELINE Estimated fuel use for a gasoline Challenger preview.
% Part-load efficiency, idle flow and enrichment are model assumptions.
% Light cruise and full power are reference points for the smooth estimate
% at intermediate RPM and load. Road speed comes from the dry-strip model.
settings=engineRPMDefaults;
validateattributes(startingGallons,{'numeric'}, ...
    {'scalar','real','finite','>=',0,'<=',settings.fuelTankGallons});
driveTime=simulation.time(:);
rpm=simulation.rpm(:);
pedal=simulation.throttle(:);
options=simulation.options;
[time,mph]=engineSpeedTimeline(simulation,startupSeconds);
driveMPH=mph(end-numel(rpm)+1:end);

% Carry a short history of load so a quick pedal change and a sustained
% pull produce different enrichment. Requested torque responds immediately.
loadHistory=pedal;
for k=2:numel(driveTime)
    response=-expm1(-(driveTime(k)-driveTime(k-1))/.45);
    loadHistory(k)=loadHistory(k-1)+response*(pedal(k)-loadHistory(k-1));
end
speedFraction=rpm/options.maxRPM;
torqueShape=(.68+.32*exp(-((speedFraction-.57)/.30).^2)).* ...
    max(.35,1-.28*speedFraction.^4);
shaftKW=850*pedal.^1.15.*torqueShape.*rpm*(2*pi/60000);
idleGPH=.55*(rpm/options.idleRPM).^.65;
enrichment=max(0,(loadHistory-.55)/.45).^2;
% Effective fuel mass per kWh of requested power, including extra fuel
% at high load, divided by assumed kg per US gallon.
fuelPerKWh=.28+.18*loadHistory.^1.5+.19*enrichment;
fuelGPH=idleGPH+shaftKW.*fuelPerKWh/2.8;

% Closed-throttle overrun can cut fuel when the wheels are driving the
% engine. Blend back to normal fueling as speed or engine RPM drops.
overrun=max(0,min(1,(rpm-options.idleRPM-350)/400)).* ...
    max(0,min(1,(driveMPH-7)/6)).*max(0,1-pedal/.025);
fuelGPH=fuelGPH.*(1-overrun);
if startupSeconds>0
    startupClock=linspace(0,startupSeconds,25)';
    startupFlow=.55+1.4*exp(-startupClock/.75);
    time=[startupClock(1:end-1);driveTime+startupSeconds];
    mph=[zeros(numel(startupClock)-1,1);driveMPH];
    fuelGPH=[startupFlow(1:end-1);fuelGPH];
end
used=cumtrapz(time,fuelGPH)/3600;
miles=cumtrapz(time,mph)/3600;
emptyTime=NaN;
emptyIndex=find(used>=startingGallons,1);
if ~isempty(emptyIndex)
    if emptyIndex==1
        emptyTime=time(1);
    else
        prior=emptyIndex-1;
        fraction=(startingGallons-used(prior))/(used(emptyIndex)-used(prior));
        emptyTime=time(prior)+fraction*(time(emptyIndex)-time(prior));
    end
end
fuel=struct('time',time,'remaining',max(0,startingGallons-used), ...
    'used',used,'miles',miles,'gph',fuelGPH,'emptyTime',emptyTime);
end
