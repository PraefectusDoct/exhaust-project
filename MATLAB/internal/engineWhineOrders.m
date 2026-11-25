function [frequency,groups,summary]=engineWhineOrders(tracks,rowPitch,groups,guides,mode)
%ENGINEWHINEORDERS Consolidate durable whine ridges in crank-order space.
frequency=tracks.Hz./rowPitch;
summary=struct('stableTracks',0,'recoveredTracks',0,'referenceHz',[]);
if mode==0 || ~ismember('TrackId',tracks.Properties.VariableNames),return;end
eligible=tracks.TrackId>0;
rows=find(eligible);
[ids,~,index]=unique(tracks.TrackId(rows));
if isempty(ids),return;end
observations=accumarray(index,rows,[],@(r){r});
centers=zeros(size(ids));power=centers;spread=centers;
confirmed=false(size(ids));stable=confirmed;
for k=1:numel(ids)
    r=observations{k};
    if numel(r)<6 || any(groups(r)=="engine") || min(tracks.Hz(r))<=guides(1) || ...
            max(tracks.Time(r))-min(tracks.Time(r))<.05 || max(rowPitch(r))/min(rowPitch(r))<1.045
        continue
    end
    centers(k)=median(frequency(r));
    detune=abs(log2(frequency(r)/centers(k)));
    spread(k)=median(detune);
    rpmMotion=log2(rowPitch(r));rpmMotion=rpmMotion-mean(rpmMotion);
    measuredMotion=log2(tracks.Hz(r));
    slope=dot(rpmMotion,measuredMotion-mean(measuredMotion))/dot(rpmMotion,rpmMotion);
    stable(k)=spread(k)<.035 && mean(detune<.065)>=.8 && slope>=.65 && slope<=1.35;
    confirmed(k)=stable(k) && all(groups(r)=="whine");
    power(k)=sum(tracks.Amplitude(r).^2);
end
support=find(confirmed);
if isempty(support),return;end
% Use the strongest representative of nearby confirmed orders. The pitch
% tolerance stays narrow enough to preserve distinct audible tone families.
[~,order]=sort(power(support),'descend');
representatives=zeros(0,1);
for k=reshape(support(order),1,[])
    near=find(abs(log2(centers(k)./centers(representatives)))<.018,1);
    if isempty(near)
        representatives(end+1,1)=k; %#ok<AGROW>
        near=numel(representatives);
    end
    frequency(observations{k})=centers(representatives(near));
end
recovered=0;
if mode==2
    for k=reshape(find(stable & ~confirmed),1,[])
        r=observations{k};
        if any(groups(r)~="unassigned") || min(tracks.Hz(r))<guides(2) || spread(k)>.023
            continue
        end
        [delta,j]=min(abs(log2(centers(k)./centers(representatives))));
        if delta>.014,continue;end
        supporting=representatives(j);
        supportRows=observations{supporting};
        % Require a nearby fragment in time as well as a common moving
        % order. A distant coincidence or stationary noise stays unassigned.
        gap=max(min(tracks.Time(r))-max(tracks.Time(supportRows)), ...
            min(tracks.Time(supportRows))-max(tracks.Time(r)));
        if gap>.15 || power(k)<.035*power(supporting),continue;end
        groups(r)="whine";
        frequency(r)=centers(supporting);
        recovered=recovered+1;
    end
end
summary=struct('stableTracks',nnz(confirmed),'recoveredTracks',recovered, ...
    'referenceHz',centers(representatives));
end
