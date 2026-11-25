function test_engine_speed
%TEST_ENGINE_SPEED Speed initialization, creep, audio alignment and continuity.
addpath(fullfile(fileparts(fileparts(mfilename('fullpath'))),'internal'));
idle=simulateEngine([0 0;20 0],struct('duration',20));
assert(idle.vehicleSpeed(1)==0 && all(diff(idle.vehicleSpeed)>=-1e-12));
assert(abs(idle.vehicleSpeed(end)/.44704-4)<.02);
[time,mph]=engineSpeedTimeline(idle,4.2);
assert(all(interp1(time,mph,[0 1 3 4.2])==0));
assert(abs(mph(end)-4)<.02);
drive=simulateEngine([0 .2;1 .2],struct('duration',1,'initialRPM',3000,'initialGear',4));
settings=engineRPMDefaults;
expected=3000*60/(settings.gearRatios(4)*settings.finalDriveRatio*settings.tireRevolutionsPerMile);
assert(abs(drive.vehicleSpeed(1)/.44704-expected)<1e-10);
idleRolling=simulateEngine([0 .1;1 .1],struct('duration',1));
assert(idleRolling.vehicleSpeed(1)>0);
coast=simulateEngine([0 1;8 1;8.1 0;90 0],struct('duration',90));
assert(any(diff(coast.gear)<0) && coast.gear(end)==1);
assert(abs(coast.vehicleSpeed(end)/.44704-4)<.1);
assert(max(abs(diff(coast.vehicleSpeed)))<.25);
stopped=simulateEngine([0 0;5 0],struct('duration',5,'creepSpeedMPH',0));
assert(all(stopped.vehicleSpeed==0));
fprintf('MPH checks passed: stationary startup, smooth creep, gear/RPM initial speed and continuous coasting.\n');
end
