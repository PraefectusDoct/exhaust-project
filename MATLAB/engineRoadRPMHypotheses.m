function hypotheses=engineRoadRPMHypotheses
%ENGINEROADRPMHYPOTHESES Nominal stock gearing; not inferred clip telemetry.
% 2023 Dodge Charger specification, 8HP90 / 2.62 axle, 305/35ZR20 tire
% listed at 731 revolutions per mile. No converter or tire slip is modeled.
% https://s3.amazonaws.com/chryslermedia.iconicweb.com/mediasite/specs/2023_DG_Charger_ChargerSRT_SP.pdf
settings=engineRPMDefaults;
ratios=settings.gearRatios(:);axle=settings.finalDriveRatio;
revolutionsPerMile=settings.tireRevolutionsPerMile;
rpmPerMPH=revolutionsPerMile/60*axle*ratios;
hypotheses=table((1:8)',ratios,60*rpmPerMPH,80*rpmPerMPH,90*rpmPerMPH, ...
    'VariableNames',{'Gear','Ratio','RPM_at_60mph','RPM_at_80mph','RPM_at_90mph'});
end
