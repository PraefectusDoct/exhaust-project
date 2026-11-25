function [rpm,speed,fuel,position]=createEngineGaugeCluster(parent)
%CREATEENGINEGAUGECLUSTER Construct persistent instrument axes.
grid=uigridlayout(parent,[1 2],'ColumnWidth',{'1x','1x'}, ...
    'Padding',[0 0 0 0],'ColumnSpacing',4,'RowSpacing',4,'Tag','EngineGaugeCluster');
grid.Layout.Row=2;
rpm=uiaxes(grid,'Tag','RPMGauge');rpm.Layout.Row=1;rpm.Layout.Column=1;
speed=uiaxes(grid,'Tag','SpeedGauge');speed.Layout.Row=1;speed.Layout.Column=2;
fuel=uiaxes(grid,'Tag','FuelGauge');fuel.Layout.Row=2;fuel.Layout.Column=[1 2];
position=uiaxes(grid,'Tag','PositionGauge');position.Layout.Row=3;position.Layout.Column=[1 2];
grid.RowHeight={'1x',82,100};
if isprop(speed,'Tooltip')
    speed.Tooltip='Estimated road speed, not telemetry. Startup is stationary; afterward Drive, no brakes and illustrative creep are assumed.';
end
end
