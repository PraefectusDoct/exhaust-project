function [time,mph]=engineSpeedTimeline(simulation,startupSeconds)
%ENGINESPEEDTIMELINE Align estimated road speed to the audio/startup clock.
% Prefer the integrated vehicle state over RPM-derived speed during converter
% slip and shifts. A startup prefix is stationary, with Drive creep afterward.
if nargin<2,startupSeconds=0;end
time=simulation.time(:);
if isfield(simulation,'vehicleSpeed')
    mph=max(0,simulation.vehicleSpeed(:))/.44704;
else
    settings=engineRPMDefaults;
    if isfield(simulation,'options')
        options=simulation.options;
        for name={'gearRatios','finalDriveRatio','tireRevolutionsPerMile'}
            if isfield(options,name{1}),settings.(name{1})=options.(name{1});end
        end
    end
    ratios=settings.gearRatios(:);
    while numel(ratios)<max(simulation.gear),ratios(end+1)=.82*ratios(end);end %#ok<AGROW>
    mph=simulation.rpm(:)*60./(ratios(simulation.gear(:))* ...
        settings.finalDriveRatio*settings.tireRevolutionsPerMile);
end
if startupSeconds>0
    time=[0;time+startupSeconds];mph=[0;mph];mph(2)=0;
end
end
