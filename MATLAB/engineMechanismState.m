function state=engineMechanismState(angle,throttle)
%ENGINEMECHANISMSTATE Educational 90-degree V8 slider-crank geometry.
% Unitless geometry, shared crankpins and bank-offset rods. No combustion,
% firing sequence, valve timing, manifold pressure or component forces modeled.
validateattributes(angle,{'numeric'},{'scalar','real','finite'});
validateattributes(throttle,{'numeric'},{'scalar','real','finite','>=',0,'<=',1});
radius=.35;rodLength=1.45;
throws=[0 pi/2 3*pi/2 pi];positions=[-1.5 -.5 .5 1.5];
pin=zeros(8,3);piston=pin;axes=pin;
for bank=1:2
    side=2*bank-3;unit=[side*sin(pi/4) cos(pi/4) 0];
    for cylinder=1:4
        index=(bank-1)*4+cylinder;
        phase=angle+throws(cylinder);
        point=[radius*sin(phase) radius*cos(phase) positions(cylinder)+side*.07];
        projection=dot(point(1:2),unit(1:2));
        travel=projection+sqrt(rodLength^2-radius^2+projection^2);
        center=travel*unit;center(3)=point(3);
        pin(index,:)=point;piston(index,:)=center;axes(index,:)=unit;
    end
end
state=struct('crankPin',pin,'piston',piston,'bankAxis',axes, ...
    'rodLength',rodLength,'crankRadius',radius, ...
    'throttleAngleDegrees',3+82*throttle);
end
