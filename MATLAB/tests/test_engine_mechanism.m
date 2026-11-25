function test_engine_mechanism
%TEST_ENGINE_MECHANISM Check slider-crank constraints without audio or a UI.
addpath(fullfile(fileparts(fileparts(mfilename('fullpath'))),'internal'));
travel=zeros(8,49);
for k=1:49
    angle=2*pi*(k-1)/48;state=engineMechanismState(angle,.5);
    lengths=sqrt(sum((state.piston-state.crankPin).^2,2));
    assert(max(abs(lengths-state.rodLength))<1e-12);
    assert(all(abs(state.piston(:,3)-state.crankPin(:,3))<eps));
    assert(all(abs(state.bankAxis(:,1).^2+state.bankAxis(:,2).^2-1)<eps));
    travel(:,k)=sum(state.piston.*state.bankAxis,2);
    repeated=engineMechanismState(angle+2*pi,.5);
    assert(max(abs(repeated.piston-state.piston),[],'all')<1e-12);
end
assert(max(abs((max(travel,[],2)-min(travel,[],2))-.7))<1e-12);
closed=engineMechanismState(0,0);open=engineMechanismState(0,1);
assert(closed.throttleAngleDegrees==3 && open.throttleAngleDegrees==85);
fprintf('Engine mechanism checks passed: fixed rod lengths, stroke, bank geometry, periodicity and throttle travel.\n');
end
