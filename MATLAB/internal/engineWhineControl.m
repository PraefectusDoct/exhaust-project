function [level,boost,bypass]=engineWhineControl(t,pedal,speed,shift,transient,opt)
%ENGINEWHINECONTROL Causal, dimensionless sound controls, not manifold PSI.
% speed is normalized RPM. A light pedal opens the bypass. Reapply load
% after torque intervention without restarting the mechanical whine.
boost=zeros(size(t));bypass=ones(size(t));
target=(.16+.84*pedal.^opt.whinePedalExponent).*(.35+.65*sqrt(speed));
if opt.dynamicWhine
    demand=min(1,max(0,(pedal-.10)/.67));
    closure=demand.^2.*(3-2*demand);
    bypass=follow(t,1-closure,.045,.075);
    flow=(1-bypass).*(.25+.75*sqrt(speed)).*(.78+.22*shift);
    boost=follow(t,flow,.095,.055);
    target=target.*(.62+.48*boost);
end
target=target.*(1+opt.transientWhineStrength*transient);
level=follow(t,target,opt.whineAttack,opt.whineRelease);
end

function value=follow(t,target,rise,fall)
value=target;
for j=2:numel(t)
    tau=fall;
    if target(j)>value(j-1),tau=rise;end
    value(j)=value(j-1)+(target(j)-value(j-1))*(1-exp(-(t(j)-t(j-1))/tau));
end
end
