local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local VirtualInputManager = game:GetService("VirtualInputManager")
local GuiService = game:GetService("GuiService")
local tweenService = game:GetService("TweenService")

local lp = Players.LocalPlayer
local targetRemote = ReplicatedStorage:WaitForChild("Remote_Event")
local enemyService = workspace:WaitForChild("EnemyService")
local remoteEvent = ReplicatedStorage:WaitForChild("Remote_Event")

local isLooping = false
local loopSpeed = 0.1 
local capturedArgs = nil
local clickDetected = false
local currentFarmThread = nil

local ATTACK_SPEED = 0.1 
local enemyNames = {
    "[Lv.150] NameLess Hero",
    "[Lv.750] Moraros",
    "[Lv.3000] Magador",
    "[Lv.4000] Ragaros",
    "[Lv.6000] Velik",
    "[Lv.15000] Hraegon",
    "[Lv.15000] Niflor",
    "[Lv.15000] Surtrik",
    "[Lv.15000] Thorvak",
    "[Lv.???] Gelaros",
    "[Lv.8500] Nivaron"
}

local deadEnemies = {}
local tweenInfo = TweenInfo.new(0.05, Enum.EasingStyle.Linear, Enum.EasingDirection.Out)

local capturedSkills = { ["Z"] = nil, ["X"] = nil, ["C"] = nil }
local skillLooping = { ["Z"] = false, ["X"] = false, ["C"] = false }
local SKILL_LOOP_SPEED = 0.1 
local currentKeyDetecting = nil

local function startRemoteLoop()
    if isLooping then return end
    isLooping = true
    
    task.spawn(function()
        while isLooping and capturedArgs do
            targetRemote:FireServer(unpack(capturedArgs))
            task.wait(loopSpeed)
        end
    end)
end

local function startSkillLoop(key, args)
    if skillLooping[key] then return end
    skillLooping[key] = true
    
    task.spawn(function()
        while skillLooping[key] and args do
            targetRemote:FireServer(unpack(args))
            task.wait(SKILL_LOOP_SPEED)
        end
    end)
end

if not _G.Hooked_Setup then
    _G.Hooked_Setup = true
    local oldFireServer
    oldFireServer = hookmetamethod(game, "__namecall", function(self, ...)
        local method = getnamecallmethod()
        local args = {...}
        
        if self == targetRemote and method == "FireServer" then
            if clickDetected and not isLooping then
                capturedArgs = args 
                startRemoteLoop()
            end
            
            if currentKeyDetecting then
                local key = currentKeyDetecting
                capturedSkills[key] = args
                currentKeyDetecting = nil 
                startSkillLoop(key, args) 
            end
        end
        
        return oldFireServer(self, ...)
    end)
end

local function getAttackArgs()
    local b = buffer.create(8)
    buffer.writeu32(b, 0, 0xededefaa)
    buffer.writeu32(b, 4, 0x6853b200)
    return { [1] = b }
end

local function isAlive(model)
    if not model or deadEnemies[model] or not model:IsDescendantOf(enemyService) then 
        return false 
    end
    local humanoid = model:FindFirstChild("Humanoid")
    if humanoid and humanoid.Health < 1 then
        deadEnemies[model] = true
        return false
    end
    return true
end

local function getTarget()
    for _, name in ipairs(enemyNames) do
        local enemy = enemyService:FindFirstChild(name)
        if enemy and isAlive(enemy) then
            return enemy
        end
    end
    return nil
end

local function getNearbyFrostMinions(centerPart)
    local targets = {}
    if not centerPart then return targets end
    
    for _, child in ipairs(enemyService:GetChildren()) do
        if child.Name == "[Lv.4000] Ragaros" and isAlive(child) then
            local distance = (centerPart.Position - child.WorldPivot.Position).Magnitude
            if distance <= 1 then
                table.insert(targets, child)
            end
        end
    end
    return targets
end

local function applyVelocityLock(rootPart)
    local velocityLock = rootPart:FindFirstChild("FarmVelocity")
    if not velocityLock then
        velocityLock = Instance.new("BodyVelocity")
        velocityLock.Name = "FarmVelocity"
        velocityLock.Velocity = Vector3.new(0, 0, 0) 
        velocityLock.MaxForce = Vector3.new(math.huge, math.huge, math.huge) 
        velocityLock.Parent = rootPart
    end
    return velocityLock
end

local function attackMonster(target, rootPart, humanoid)
    applyVelocityLock(rootPart)

    local targetPivot = target.WorldPivot
    rootPart.CFrame = targetPivot * CFrame.new(0, 1.5, 3)
    task.wait(0.05)
    
    while isAlive(target) and humanoid.Health >= 1 and currentFarmThread == coroutine.running() do
        local targetRoot = target:FindFirstChild("HumanoidRootPart")
        local targetHumanoid = target:FindFirstChild("Humanoid")
        
        if targetHumanoid and targetHumanoid.Health < 1 then 
            break 
        end
        
        if targetRoot then
            local targetCFrame = targetRoot.CFrame * CFrame.new(0, 1.5, 3)
            local tween = tweenService:Create(rootPart, tweenInfo, {CFrame = targetCFrame})
            tween:Play()
        else
            local targetCFrame = target.WorldPivot * CFrame.new(0, 1.5, 3)
            local tween = tweenService:Create(rootPart, tweenInfo, {CFrame = targetCFrame})
            tween:Play()
        end
        
        local args = getAttackArgs()
        remoteEvent:FireServer(unpack(args))
        
        task.wait(ATTACK_SPEED)
    end
    
    deadEnemies[target] = true
end

local function startMainFarm()
    currentFarmThread = coroutine.running()
    
    while currentFarmThread == coroutine.running() do
        task.wait()
        local character = lp.Character
        if not character then continue end
        
        local rootPart = character:FindFirstChild("HumanoidRootPart")
        local humanoid = character:FindFirstChild("Humanoid")
        if not rootPart or not humanoid or humanoid.Health < 1 then continue end
        
        local target = getTarget()
        
        if target then
            local initialPivot = target.WorldPivot
            attackMonster(target, rootPart, humanoid)
            
            if target.Name == "[Lv.4000] Frost Minion" then
                while currentFarmThread == coroutine.running() do
                    local nearbyMinions = getNearbyFrostMinions(initialPivot)
                    if #nearbyMinions == 0 then break end
                    
                    for _, minion in ipairs(nearbyMinions) do
                        if isAlive(minion) and humanoid.Health >= 1 and currentFarmThread == coroutine.running() then
                            attackMonster(minion, rootPart, humanoid)
                        end
                    end
                    task.wait(0.1)
                end
            end
        else
            applyVelocityLock(rootPart)
            rootPart.CFrame = rootPart.CFrame
            task.wait(0.1)
        end
    end
end

local function runInputAutomation()
    isLooping = false
    capturedArgs = nil
    clickDetected = false
    
    for _, key in ipairs({"Z", "X", "C"}) do
        skillLooping[key] = false
        capturedSkills[key] = nil
    end

    local clickConnection
    clickConnection = UserInputService.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 then
            clickDetected = true
            clickConnection:Disconnect() 
        end
    end)

    task.spawn(function()
        task.wait(1)
        VirtualInputManager:SendKeyEvent(true, Enum.KeyCode.Three, false, game)
        task.wait()
        VirtualInputManager:SendKeyEvent(false, Enum.KeyCode.Three, false, game)
        task.wait(0.2) 
        
        VirtualInputManager:SendMouseMoveEvent(960, 540, game)
        task.wait(0.05)
        VirtualInputManager:SendMouseButtonEvent(960, 540, 0, true, game, 0)
        task.wait()
        VirtualInputManager:SendMouseButtonEvent(960, 540, 0, false, game, 0)
        task.wait(0.5)

        for _, key in ipairs({"Z", "X", "C"}) do
            currentKeyDetecting = key
            VirtualInputManager:SendKeyEvent(true, Enum.KeyCode[key], false, game)
            task.wait(0.05)
            VirtualInputManager:SendKeyEvent(false, Enum.KeyCode[key], false, game)
            task.wait(1)
        end
    end)
end

local function safe(v, char)
    return (v == workspace.CurrentCamera)
        or (v == char)
        or (v == enemyService)
end

local function cleanMap(char)
    for _, v in pairs(workspace:GetChildren()) do
        if not safe(v, char) then
            pcall(function()
                v:Destroy()
            end)
        end
    end
end

if not _G.MapCleanConnected then
    _G.MapCleanConnected = true
    workspace.ChildAdded:Connect(function(v)
        task.wait()
        local currentCharacter = lp.Character
        if currentCharacter and not safe(v, currentCharacter) then
            pcall(function()
                v:Destroy()
            end)
        end
    end)
end

task.spawn(function()
    while task.wait(5) do
        for enemy, _ in pairs(deadEnemies) do
            if not enemy or not enemy.Parent or (enemy:FindFirstChild("Humanoid") and enemy.Humanoid.Health >= 1) then
                deadEnemies[enemy] = nil
            end
        end
    end
end)

if not _G.AntiAFKConnected then
    _G.AntiAFKConnected = true
    lp.Idled:Connect(function()
        VirtualInputManager:SendKeyEvent(true, Enum.KeyCode.W, false, game)
        task.wait()
        VirtualInputManager:SendKeyEvent(false, Enum.KeyCode.W, false, game)
    end)
end

local function setupCharacter(character)
    cleanMap(character)
    runInputAutomation()
    
    task.spawn(startMainFarm)
    
    local humanoid = character:WaitForChild("Humanoid")
    humanoid.Died:Connect(function()
        currentFarmThread = nil
        isLooping = false
        for key, _ in pairs(skillLooping) do
            skillLooping[key] = false
        end
    end)
end

lp.CharacterAdded:Connect(setupCharacter)

GuiService:SetGameplayPausedNotificationEnabled(false)
if lp.Character then
    setupCharacter(lp.Character)
end

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local LocalPlayer = Players.LocalPlayer

local function GetChar()
    return LocalPlayer.Character or LocalPlayer.CharacterAdded:Wait()
end

local Char = GetChar()
local Head = Char:WaitForChild("Head")

if Head:FindFirstChild("BenText") then
    Head:FindFirstChild("BenText"):Destroy()
end

if Char:FindFirstChild("RGB_ESP") then
    Char:FindFirstChild("RGB_ESP"):Destroy()
end

local Billboard = Instance.new("BillboardGui")
Billboard.Name = "BenText"
Billboard.Parent = Head
Billboard.Adornee = Head
Billboard.Size = UDim2.new(6, 0, 1, 0)
Billboard.StudsOffset = Vector3.new(0, 3, 0)
Billboard.AlwaysOnTop = true

local Frame = Instance.new("Frame")
Frame.Parent = Billboard
Frame.BackgroundTransparency = 1
Frame.Size = UDim2.new(1, 0, 1, 0)

local Text = Instance.new("TextLabel")
Text.Parent = Frame
Text.BackgroundTransparency = 1
Text.Size = UDim2.new(0.72, 0, 1, 0)
Text.Position = UDim2.new(0, 0, 0, 0)
Text.Text = "BenJaMinX"
Text.TextScaled = true
Text.Font = Enum.Font.GothamBold

local Img = Instance.new("ImageLabel")
Img.Parent = Frame
Img.BackgroundTransparency = 1
Img.Size = UDim2.new(0.25, 0, 0.8, 0)
Img.Position = UDim2.new(0.73, 0, 0.1, 0)
Img.Image = "rbxassetid://130000599184953"
Img.ScaleType = Enum.ScaleType.Fit

task.spawn(function()
    while true do
        local t = tick()
        local col = Color3.fromHSV((t % 4) / 4, 1, 1)
        Text.TextColor3 = col
        task.wait()
    end
end)

local HL = Instance.new("Highlight")
HL.Name = "RGB_ESP"
HL.FillTransparency = 1
HL.OutlineTransparency = 0
HL.Parent = Char

task.spawn(function()
    while true do
        local t = tick()
        HL.OutlineColor = Color3.fromHSV((t % 4) / 4, 1, 1)
        task.wait()
    end
end)
