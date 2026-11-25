function [evidence,tracks] = candidateWhineEvidence(trackIds,ids,time,hz,amplitude,engineMax,whineMin)
%CANDIDATEWHINEEVIDENCE Conservative family evidence, independent of filenames.
count = numel(trackIds);
movement = zeros(count,1); family = movement; drops = movement;
explained = movement; frames = movement; duration = movement; middle = movement;
tracks = cell(count,1);
for k = 1:count
    selected = ids==trackIds(k);
    [t,~,which] = unique(time(selected));
    f = accumarray(which,hz(selected),[],@median);
    a = accumarray(which,amplitude(selected),[],@mean);
    tracks{k} = struct('time',t,'hz',f,'amplitude',a);
    frames(k) = numel(t);
    if isempty(t), continue; end
    duration(k) = t(end)-t(1); middle(k) = median(f);
    ordered = sort(log(max(f,eps)));
    lo = ordered(max(1,round(.1*numel(f))));
    hi = ordered(max(1,round(.9*numel(f))));
    movement(k) = min(1,max(0,(hi-lo)/.18));
    if numel(f)>3
        jumps = diff(log(max(f,eps)));
        % Only abrupt frequency drops are evidence of a possible shift.
        drops(k) = min(1,sum(jumps<-.055)/2);
    end
end
high = find(middle>=whineMin & frames>=3 & duration>=.06);
% Bound pairwise work for dense fits, keeping the most persistent tracks.
if numel(high)>256
    [~,order] = sort(frames(high).*duration(high),'descend');
    high = high(order(1:256));
end
low = find(middle>30 & middle<=engineMax & frames>=5);
for position = 1:numel(high)
    k = high(position);
    for otherPosition = position+1:numel(high)
        j = high(otherPosition);
        ratio = max(middle(k),middle(j))/max(eps,min(middle(k),middle(j)));
        if ratio<1.12 || ratio>6.1, continue; end
        target = rationalDistance(ratio,6);
        if target>.06, continue; end
        [score,~,jointDrop] = pairEvidence(tracks{k},tracks{j});
        family(k) = max(family(k),score);
        family(j) = max(family(j),score);
        drops([k j]) = max(drops([k j]),jointDrop);
    end
    % High engine orders are a competing explanation. A near-integer ratio
    % to a persistent low order is insufficient evidence for a supercharger.
    for j = low(:)'
        ratio = middle(k)/middle(j);
        if ratio<2 || ratio>40 || abs(ratio-round(ratio))/ratio>.006, continue; end
        [score,dispersion] = pairEvidence(tracks{k},tracks{j});
        if dispersion<.009, explained(k) = max(explained(k),score); end
    end
end
% Tracking often fragments one moving order at cuts or rapid sweeps. Carry
% family support across adjacent, frequency-continuous fragments rather
% than requiring every short fragment to establish a family independently.
for pass = 1:2
    for position = 1:numel(high)
        k = high(position);
        for otherPosition = position+1:numel(high)
            j = high(otherPosition);
            first = tracks{k}; second = tracks{j};
            if first.time(1)>second.time(1)
                first = tracks{j}; second = tracks{k};
            end
            gap = second.time(1)-first.time(end);
            if gap<-.025 || gap>.18, continue; end
            frequencyGap = abs(log(second.hz(1)/first.hz(end)));
            if frequencyGap>.08, continue; end
            support = .95*max(family([k j]));
            inheritedMovement = .9*max(movement([k j]));
            family([k j]) = max(family([k j]),support);
            movement([k j]) = max(movement([k j]),inheritedMovement);
        end
    end
end
% Shared motion alone cannot distinguish high engine harmonics from blower
% orders. Keep a strong competing engine explanation during acceleration as
% well as idle. Ambiguous high tracks stay unassigned, not muted or forced
% into engine. Integer-related blower orders can remain uncertain too.
competition = .75-.10*min(1,movement/.4);
confidence = (.8*family+.15*movement+.05*drops).*(1-competition.*explained);
% A stationary family can be useful evidence only when persistent and not
% explained by low engine orders; motion itself is never mandatory.
stationary = movement<.15 & duration>=.5 & frames>=12;
confidence(stationary) = max(confidence(stationary), ...
    .82*family(stationary).*(1-.75*explained(stationary)));
confidence(family<.45) = min(confidence(family<.45),.35);
confidence = min(1,max(0,confidence));
evidence = table(movement,family,drops,explained,frames,confidence, ...
    'VariableNames',{'MovementEvidence','FamilyEvidence','GearDropEvidence', ...
    'EngineExplainedEvidence','EvidenceFrames','WhineConfidence'});
end

function distance = rationalDistance(ratio,maximum)
distance = Inf;
for denominator = 1:maximum
    numerator = round(ratio*denominator);
    if numerator<=maximum && numerator>denominator
        distance = min(distance,abs(ratio-numerator/denominator)/ratio);
    end
end
end

function [score,dispersion,jointDrop] = pairEvidence(first,second)
score = 0; dispersion = Inf; jointDrop = 0;
start = max(first.time(1),second.time(1));
finish = min(first.time(end),second.time(end));
if finish-start<.06, return; end
t = linspace(start,finish,24)';
a = log(interp1(first.time,first.hz,t));
b = log(interp1(second.time,second.hz,t));
ratio = a-b; dispersion = median(abs(ratio-median(ratio)));
if dispersion>.05, return; end
dynamic = max(std(a),std(b))>.025;
if dynamic
    similarity = correlation(a,b);
    da = diff(a); db = diff(b);
    direction = mean(sign(da)==sign(db));
    differential = correlation(da,db);
    sharedMotion = max(similarity,.65*direction+.35*max(0,differential));
    if sharedMotion<.65, return; end
    score = sharedMotion*max(0,1-dispersion/.09);
else
    % Stable narrowband families must also share an amplitude envelope.
    aa = interp1(first.time,first.amplitude,t);
    ab = interp1(second.time,second.amplitude,t);
    coherence = correlation(aa,ab);
    if coherence<.65 || finish-start<.5, return; end
    score = (.75+.25*coherence)*max(0,1-dispersion/.02);
end
jointDrop = min(1,sum(diff(a)<-.035 & diff(b)<-.035)/2);
end

function value = correlation(a,b)
a = a-mean(a); b = b-mean(b);
value = dot(a,b)/max(norm(a)*norm(b),eps);
end
