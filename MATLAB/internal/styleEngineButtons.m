function styleEngineButtons(fig)
%STYLEENGINEBUTTONS Give engine-preview actions distinct, readable colors.
%   Changes buttons only, preserving the figure and its current UI theme.
    buttons = findall(fig,'-isa','matlab.ui.control.Button');
    for index = 1:numel(buttons)
        button = buttons(index);
        action = lower(string(button.Text) + " " + string(button.Tag));
        if contains(action,"stop") || button.Tag=="EngineCancelCalculation"
            color = [.55 .16 .18];
        elseif contains(action,"delete") || contains(action,"remove")
            color = [.55 .25 .08];
        elseif contains(action,"play")
            color = [.10 .40 .25];
        elseif contains(action,"calibrat") || contains(action,"fit first")
            color = [.38 .23 .55];
        elseif contains(action,"add point")
            color = [.08 .37 .37];
        elseif contains(action,"choose") || contains(action,"browse") || ...
                ~isempty(regexp(char(action),'\.(mp3|wav|flac|m4a|ogg|aiff)\b','once'))
            color = [.23 .36 .44];
        else
            % Includes reconstruct, update groups, and the dynamic review action.
            color = [.12 .33 .58];
        end
        button.BackgroundColor = color;
        button.FontColor = [1 1 1];
        button.FontWeight = 'bold';
    end
end
