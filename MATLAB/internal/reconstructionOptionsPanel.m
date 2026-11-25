function api = reconstructionOptionsPanel(parent,onChange)
%RECONSTRUCTIONOPTIONSPANEL Compact controls for multiband reconstruction.
%   API.GETOPTIONS() returns reconstruction name-value options as a struct.
%   ONCHANGE, when supplied, is called without arguments after an edit.
    if nargin<2, onChange = []; end

    grid = uigridlayout(parent,[3 4], ...
        'ColumnWidth',{'1x',55,'1x',55},'RowHeight',{28,28,28}, ...
        'Padding',[4 4 4 4],'RowSpacing',5,'ColumnSpacing',5);

    labelAt('Low tones',1,1);
    lowTones = integerAt(48,1,2,'LowBandTones', ...
        'Initial tones per low-frequency window below 1500 Hz. Extra passes may add up to 12 tones each, with a final safety cap of 128.');
    labelAt('High tones',1,3);
    highTones = integerAt(64,1,4,'HighBandTones', ...
        'Initial tones per high-frequency window at or above 1500 Hz. Extra passes may add up to 12 missed tones each, with a final safety cap of 128.');
    labelAt('Extra passes',2,1);
    passes = integerAt(2,2,2,'ResidualPasses', ...
        'Additional residual fitting passes after the initial fit. Zero disables extra passes. More passes take more computation.');
    passes.Limits = [0 4];
    labelAt('High noise',2,3);
    highNoise = uieditfield(grid,'numeric','Value',.6,'Limits',[0 1], ...
        'ValueChangedFcn',@changed,'Tag','HighNoiseMix', ...
        'Tooltip','High-frequency residual noise mix: zero omits it; one uses the full estimated residual.');
    highNoise.Layout.Row = 2; highNoise.Layout.Column = 4;
    amplitude = uicheckbox(grid,'Text','Fit changing tone amplitudes','Value',true, ...
        'ValueChangedFcn',@changed,'Tag','UseAmplitudeModulation', ...
        'Tooltip','Allow tone amplitude to vary within each analysis window to follow changes in loudness.');
    amplitude.Layout.Row = 3; amplitude.Layout.Column = [1 4];

    api = struct('getOptions',@getOptions,'layout',grid, ...
        'controls',struct('LowBandTones',lowTones,'HighBandTones',highTones, ...
        'ResidualPasses',passes,'HighNoiseMix',highNoise, ...
        'UseAmplitudeModulation',amplitude));

    function labelAt(text,row,column)
        label = uilabel(grid,'Text',text);
        label.Layout.Row = row; label.Layout.Column = column;
    end

    function control = integerAt(value,row,column,tag,helpText)
        control = uispinner(grid,'Value',value,'Limits',[1 Inf], ...
            'RoundFractionalValues','on','Step',1,'ValueChangedFcn',@changed, ...
            'Tag',tag,'Tooltip',helpText);
        control.Layout.Row = row; control.Layout.Column = column;
    end

    function options = getOptions()
        options = struct('LowBandTones',lowTones.Value, ...
            'HighBandTones',highTones.Value,'ResidualPasses',passes.Value, ...
            'HighNoiseMix',highNoise.Value,'UseAmplitudeModulation',amplitude.Value);
    end

    function changed(varargin)
        if ~isempty(onChange), onChange(); end
    end
end
