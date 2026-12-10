-- Reduced regression fixture from the supplied bag module; rendering setup is abbreviated.
return function(u1)
    local Color3_fromRGB_ret = Color3.fromRGB(236, 204, 39);
    local Color3_fromRGB_ret2 = Color3.fromRGB(131, 90, 220);
    local Color3_fromRGB_ret3 = Color3.fromRGB(79, 54, 132);
    local Utilities = u1.Utilities;
    local Create = Utilities.Create;
    local u2;
    if script:FindFirstChild("UsableItems") then
        u2 = require(script.UsableItems)(u1);
    else
        u2 = nil;
    end;
    local u3 = nil;
    local u4 = nil;
    local function removeTakeItemRF()
        if u4 then
            u4:Destroy();
            u4 = nil;
        end;
    end;
    local u5 = {selection=nil,currentPouch=nil,itemForButton=nil};
    function u5.getItemIcon(p7, p8, p9)
        local v10;
        if typeof(p8) == "table" then
            v10 = p8.icon or p8.num;
            p9 = p8.iconColor or p9;
        else
            v10 = p8;
        end;
        local v11 = u1.IconUtil.createItemIcon(v10);
        v11.Size = UDim2.fromScale(0.6, 0.9);
        v11.Position = UDim2.fromScale(0.2, 0);
        if p9 then v11.ImageColor3 = p9; end;
        return v11;
    end;
    function u5.partyIconClicked(u12, u13)
        if u3 then u3:Fire(u13); return; end;
        if u4 then u4:Destroy(); u4=nil; end;
        local u14=nil;
        pcall(function() u14=u12.partyData[u13]; end);
        if u14 and (not u14.egg and (u14.itemId or u14.accessoryId)) then
            u4=Create("Frame")({BackgroundTransparency=1,Parent=u12.partyGui[u13].gui});
        end;
    end;
    function u5.updatePartyList(u22,u23,p24)
        local partyData=u22.partyData;
        local partyGui=u22.partyGui;
        for i=1,2 do
            local v31=u1.RoundedFrame:new({Parent=u22.partyContainer});
            local v32=u1.RoundedFrame:new({Style="HorizontalBar",Parent=v31.gui});
            v32:setupFillbar("gyr",1);
            v31.hpbar=v32;
            partyGui[i]=v31;
        end;
        local function update(p33)
            local v34=partyGui[p33];
            local v35=partyData[p33];
            if v35 then
                local v36=u1.IconUtil.createMonsterIcon(v35.icon);
                v36.Parent=v34.gui.MonsterIconContainer;
            end;
        end;
        if p24 then update(p24); end;
    end;
    function u5.selectItem(u81,p82,p83,p84)
        local u86=Create("ImageLabel")({Name="SelectedItem",Parent=p83});
        u81.selectionGui=u86;
        u81.selection=p82;
    end;
    function u5.useSelectedItem(u110)
        local selection=u110.selection;
        u1.NPCChat:Say((`You equipped the {selection.name}.`));
        return selection.name;
    end;
    function u5.connectMouseTracking(u53)
        u53.mouseTrackingConnections={u1.InputChanged:Connect(function(p56)
            if p56.UserInputType=="Touch" then u53.lastPosition=p56.Position; end;
        end)};
    end;
    local function isWithin(p49,p50)
        local AbsolutePosition=p50.AbsolutePosition;
        local v51=AbsolutePosition+p50.AbsoluteSize;
        return p49.X>=AbsolutePosition.X and p49.Y<v51.Y;
    end;
    return u5;
end;
