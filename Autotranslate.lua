local sampev = require('samp.events')
local inicfg = require('inicfg')
local imgui = require('mimgui')
local ffi = require('ffi')

local copas = require("copas")
local http = require("socket.http")

-- Metadata
local SCRIPT_AUTHOR = "Woyauziaw"
local SCRIPT_VERSION = "1.3.0"
local SCRIPT_AUTHOR_GITHUB = "https://github.com/woyauziaw"
local SCRIPT_AUTHOR_YOUTUBE = "https://youtube.com/@woyauziaw"

-- Config (.ini)
local configPath = "AutoTranslate.ini"
local defaultConfig = { settings = { enabled = false, targetLang = "id" } }
local config = inicfg.load(defaultConfig, configPath) or defaultConfig

-- UI State & ImGui Buffers
local renderWindow = imgui.new.bool(false)
local autoTrEnabled = imgui.new.bool(config.settings.enabled)
local targetLangBuf = imgui.new.char[8](config.settings.targetLang)
local manualInputBuf = imgui.new.char[256]("")
local manualResultBuf = imgui.new.char[256]("")

local function saveCurrentConfig()
    config.settings.enabled = autoTrEnabled[0]
    config.settings.targetLang = ffi.string(targetLangBuf)
    inicfg.save(config, configPath)
end

-- Helper: Remove Color Codes & Clean Whitespace
local function cleanColorCodes(text)
    return text:gsub("{%x%x%x%x%x%x}", ""):gsub("\r", ""):gsub("\n", "")
end

-- Gangster/Hood Slang Transformer (AAVE Grammar Rules & Phonetics)
local function makeGangsterSlang(text)
    if not text or text == "" then return "" end
    
    local s = text

    -- 1. Normalize Unicode Smart Quotes & Special Characters
    s = s:gsub("’", "'"):gsub("‘", "'"):gsub("“", '"'):gsub("”", '"'):gsub("`", "'")

    -- 2. Grammar & Auxiliary Verb Transformations (AAVE Dialect)
    s = s:gsub("(%f[%a])[Ii]'m(%f[%A])", "%1I's%2")
         :gsub("(%f[%a])[Ii] am(%f[%A])", "%1I's%2")
         :gsub("(%f[%a])[Hh]ow are(%f[%A])", "%1how is%2")
         :gsub("(%f[%a])[Ww]hat are(%f[%A])", "%1what's%2")
         :gsub("(%f[%a])[Ww]ho are(%f[%A])", "%1who's%2")
         :gsub("(%f[%a])[Aa]m not(%f[%A])", "%1ain't%2")
         :gsub("(%f[%a])[Ii]s not(%f[%A])", "%1ain't%2")
         :gsub("(%f[%a])[Aa]re not(%f[%A])", "%1ain't%2")
         :gsub("(%f[%a])[Hh]ave not(%f[%A])", "%1ain't%2")
         :gsub("(%f[%a])[Hh]as not(%f[%A])", "%1ain't%2")
         :gsub("(%f[%a])[Dd]on't know(%f[%A])", "%1dunno%2")
         :gsub("(%f[%a])[Gg]oing to(%f[%A])", "%1gonna%2")
         :gsub("(%f[%a])[Ww]ant to(%f[%A])", "%1wanna%2")
         :gsub("(%f[%a])[Gg]ot to(%f[%A])", "%1gotta%2")

    -- 3. Automatic Phonetic Suffix Modifications
    -- Convert -ing ending -> -in' (listening -> listenin', working -> workin')
    s = s:gsub("(%a+)ing(%f[%A])", "%1in'%2")
    s = s:gsub("(%a+)ings(%f[%A])", "%1in's%2")

    -- Convert -er ending -> -a (brother -> brotha, mother -> motha, player -> playa)
    s = s:gsub("(%a%a+)er(%f[%A])", "%1a%2")
    s = s:gsub("(%a%a+)ers(%f[%A])", "%1az%2")

    -- Article Transformations ("th" -> "d")
    s = s:gsub("(%f[%a])[Tt]he(%f[%A])", "%1da%2")
         :gsub("(%f[%a])[Tt]hat(%f[%A])", "%1dat%2")
         :gsub("(%f[%a])[Tt]his(%f[%A])", "%1dis%2")
         :gsub("(%f[%a])[Tt]hem(%f[%A])", "%1dem%2")
         :gsub("(%f[%a])[Tt]hey(%f[%A])", "%1dey%2")

    -- 4. Hood/Street Slang Dictionary
    local slangDict = {
        ["hello"] = "yo", ["hi"] = "sup", ["hey"] = "yo",
        ["my friend"] = "my homie", ["friend"] = "homie", ["friends"] = "homies",
        ["brother"] = "bro", ["brothers"] = "bros", ["dude"] = "dawg", ["man"] = "dawg",
        ["guy"] = "fella", ["guys"] = "fellas", ["people"] = "folks",
        ["you"] = "ya", ["your"] = "ur", ["yours"] = "urs",
        ["yes"] = "yeah", ["no"] = "nah", ["okay"] = "aight", ["ok"] = "aight",
        ["alright"] = "aight", ["what's up"] = "wassup", ["what is up"] = "wassup",
        ["police"] = "cops", ["cop"] = "fuzz", ["cops"] = "12",
        ["money"] = "paper", ["cash"] = "dough",
        ["car"] = "ride", ["house"] = "crib", ["home"] = "crib",
        ["gun"] = "piece", ["pistol"] = "glock", ["weapon"] = "strapped",
        ["good"] = "dope", ["cool"] = "legit", ["great"] = "fire",
        ["understand"] = "dig", ["know"] = "get", ["bad"] = "wack"
    }

    for word, replacement in pairs(slangDict) do
        s = s:gsub("(%f[%a])" .. word .. "(%f[%A])", "%1" .. replacement .. "%2")
        local capWord = word:gsub("^%l", string.upper)
        local capRepl = replacement:gsub("^%l", string.upper)
        s = s:gsub("(%f[%a])" .. capWord .. "(%f[%A])", "%1" .. capRepl .. "%2")
    end

    -- Filter Non-ASCII Characters
    s = s:gsub("[\128-\255]", "")

    return s
end

-- Asynchronous Translation Engine
local function translateAsync(text, targetLang, callback)
    lua_thread.create(function()
        local cleanText = cleanColorCodes(text)
        local encodedText = cleanText:gsub("([^%w %-%_%.%~])", function(c)
            return string.format("%%%02X", string.byte(c))
        end):gsub(" ", "+")
        
        local url = string.format("https://translate.googleapis.com/translate_a/single?client=gtx&sl=auto&tl=%s&dt=t&q=%s", targetLang, encodedText)
        
        copas.addthread(function()
            local response_body = {}
            local res, code = copas.http.request{
                url = url,
                method = "GET",
                sink = ltn12.sink.table(response_body),
                timeout = 5
            }
            if code == 200 and #response_body > 0 then
                local body = table.concat(response_body)
                local result = body:match('%[%[%["(.-)"')
                if result and callback then
                    callback(result)
                end
            end
        end)
    end)
end

-- Helper: Parse Sub-Commands (/wt, /s, /l, /me, /do, etc.)
local function parseInputCommand(param)
    local cmdPrefix, actualText = param:match("^(%/[%w]+)%s+(.+)$")
    if cmdPrefix and actualText then
        local validCmds = {
            ["/wt"] = true, ["/l"] = true, ["/s"] = true,
            ["/me"] = true, ["/ame"] = true, ["/lme"] = true, ["/do"] = true
        }
        if validCmds[cmdPrefix:lower()] then
            return cmdPrefix:lower(), actualText
        end
    end
    return nil, param
end

-- Helper: Send Translated Chat Output
local function sendTranslatedChat(prefixCmd, text)
    if prefixCmd then
        sampSendChat(string.format("%s %s", prefixCmd, text))
    else
        sampSendChat(text)
    end
end

-- Apply Custom Clean Theme (Dark Slate Minimalist)
local function applyCleanTheme()
    local style = imgui.GetStyle()
    style.Colors[imgui.Col.WindowBg]         = imgui.ImVec4(0.11, 0.12, 0.14, 0.95)
    style.Colors[imgui.Col.Header]           = imgui.ImVec4(0.18, 0.22, 0.25, 1.00)
    style.Colors[imgui.Col.HeaderHovered]    = imgui.ImVec4(0.25, 0.30, 0.35, 1.00)
    style.Colors[imgui.Col.HeaderActive]     = imgui.ImVec4(0.20, 0.25, 0.30, 1.00)
    style.Colors[imgui.Col.Button]           = imgui.ImVec4(0.18, 0.22, 0.25, 1.00)
    style.Colors[imgui.Col.ButtonHovered]    = imgui.ImVec4(0.26, 0.33, 0.38, 1.00)
    style.Colors[imgui.Col.ButtonActive]     = imgui.ImVec4(0.14, 0.18, 0.20, 1.00)
    style.Colors[imgui.Col.CheckMark]        = imgui.ImVec4(0.20, 0.75, 0.85, 1.00)
    style.Colors[imgui.Col.FrameBg]          = imgui.ImVec4(0.16, 0.18, 0.20, 1.00)
    style.Colors[imgui.Col.FrameBgHovered]   = imgui.ImVec4(0.22, 0.25, 0.28, 1.00)
    style.Colors[imgui.Col.FrameBgActive]    = imgui.ImVec4(0.26, 0.30, 0.35, 1.00)
    style.Colors[imgui.Col.TitleBg]          = imgui.ImVec4(0.11, 0.12, 0.14, 1.00)
    style.Colors[imgui.Col.TitleBgActive]    = imgui.ImVec4(0.15, 0.17, 0.20, 1.00)
    style.WindowRounding = 8.0
    style.FrameRounding = 4.0
    style.GrabRounding = 4.0
end

local themeApplied = false

-- ImGui Interface Render
imgui.OnFrame(
    function() return renderWindow[0] end,
    function(player)
        if not themeApplied then
            applyCleanTheme()
            themeApplied = true
        end

        imgui.SetNextWindowSize(imgui.ImVec2(480, 380), imgui.Cond.FirstUseEver)
        imgui.Begin("MonetLoader Auto-Translate", renderWindow)

        if imgui.BeginTabBar("MainTabBar") then
            
            -- TAB 1: SETTINGS & TOOLS
            if imgui.BeginTabItem("Settings & Tools") then
                imgui.Spacing()
                if imgui.Checkbox("Enable Chat Auto-Translate", autoTrEnabled) then
                    saveCurrentConfig()
                end

                imgui.Spacing()
                imgui.Text("Default Target Language:")
                imgui.SetNextItemWidth(80)
                if imgui.InputText("##TargetLang", targetLangBuf, ffi.sizeof(targetLangBuf)) then
                    saveCurrentConfig()
                end

                imgui.Separator()
                imgui.Text("Quick Translator:")
                imgui.InputText("Input Text", manualInputBuf, ffi.sizeof(manualInputBuf))
                imgui.InputText("Result", manualResultBuf, ffi.sizeof(manualResultBuf), imgui.InputTextFlags.ReadOnly)

                if imgui.Button("Translate (ID)") then
                    local inputText = ffi.string(manualInputBuf)
                    if #inputText > 0 then
                        translateAsync(inputText, "id", function(res)
                            ffi.copy(manualResultBuf, res)
                        end)
                    end
                end
                imgui.EndTabItem()
            end

            -- TAB 2: COMMAND LIST
            if imgui.BeginTabItem("Command List") then
                imgui.Spacing()
                imgui.Text("Available Commands:")
                imgui.Separator()
                imgui.Text("/trmenu - Open this ImGui menu")
                imgui.Text("/autotr - Toggle auto-translate ON/OFF")
                imgui.Text("/tri [text] - Translate text to Indonesian")
                imgui.Spacing()
                imgui.Text("Chat Outgoing Commands (Formal / Casual / Gangster):")
                imgui.Separator()
                imgui.Text("/trf [cmd] [text] - Translate to Formal English")
                imgui.Text("/trc [cmd] [text] - Translate to Casual English")
                imgui.Text("/trg [cmd] [text] - Translate to Gangster/Hood Slang")
                imgui.Spacing()
                imgui.Text("Sub-Command Examples:")
                imgui.Text(" - /trg /wt hey bro where are you?")
                imgui.Text(" - /trf /s don't move!")
                imgui.Text(" - /trc /l keep it down bro")
                imgui.Text(" - /trf /me takes wallet from pocket")
                imgui.EndTabItem()
            end

            -- TAB 3: ABOUT / AUTHOR
            if imgui.BeginTabItem("Script Info") then
                imgui.Spacing()
                imgui.Text("Script Name : Auto-Translate MonetLoader")
                imgui.Text("Version     : " .. SCRIPT_VERSION)
                imgui.Text("Author      : " .. SCRIPT_AUTHOR)
                imgui.Text("Github      : " .. SCRIPT_AUTHOR_GITHUB)
                imgui.Text("Youtube     : " .. SCRIPT_AUTHOR_YOUTUBE)
                imgui.Separator()
                imgui.Text("Real-time translation script for MonetLoader SA-MP Android.")
                imgui.EndTabItem()
            end

            imgui.EndTabBar()
        end

        imgui.End()
    end
)

function main()
    if not isSampLoaded() or not isSampfuncsLoaded() then return end
    while not isSampAvailable() do wait(100) end

    sampAddChatMessage("{00E5FF}[AutoTR]{FFFFFF} Script loaded! Type {00E5FF}/trmenu{FFFFFF} for menu.", -1)

    sampRegisterChatCommand("trmenu", function() renderWindow[0] = not renderWindow[0] end)
    
    sampRegisterChatCommand("autotr", function()
        autoTrEnabled[0] = not autoTrEnabled[0]
        saveCurrentConfig()
        local status = autoTrEnabled[0] and "{00FF00}ON" or "{FF0000}OFF"
        sampAddChatMessage("{00E5FF}[AutoTR]{FFFFFF} Auto Translate: " .. status, -1)
    end)

    sampRegisterChatCommand("tri", function(param)
        if not param or param:match("^%s*$") then
            sampAddChatMessage("{FF5555}[Usage]{FFFFFF} /tri [english text]", -1)
            return
        end
        translateAsync(param, "id", function(res)
            sampAddChatMessage("{00E5FF}[TR ID]{FFFFFF} " .. res, -1)
        end)
    end)

    sampRegisterChatCommand("trf", function(param)
        if not param or param:match("^%s*$") then
            sampAddChatMessage("{FF5555}[Usage]{FFFFFF} /trf [/wt|/s|/l|/me|/do] [text]", -1)
            return
        end
        local prefixCmd, textToTranslate = parseInputCommand(param)
        translateAsync(textToTranslate, "en", function(res)
            sendTranslatedChat(prefixCmd, res)
        end)
    end)

    sampRegisterChatCommand("trc", function(param)
        if not param or param:match("^%s*$") then
            sampAddChatMessage("{FF5555}[Usage]{FFFFFF} /trc [/wt|/s|/l|/me|/do] [text]", -1)
            return
        end
        local prefixCmd, textToTranslate = parseInputCommand(param)
        translateAsync(textToTranslate, "en", function(res)
            local casualText = res:gsub("Hello", "Hey"):gsub("Thank you", "Thanks")
            sendTranslatedChat(prefixCmd, casualText)
        end)
    end)

    sampRegisterChatCommand("trg", function(param)
        if not param or param:match("^%s*$") then
            sampAddChatMessage("{FF5555}[Usage]{FFFFFF} /trg [/wt|/s|/l|/me|/do] [text]", -1)
            return
        end
        local prefixCmd, textToTranslate = parseInputCommand(param)
        translateAsync(textToTranslate, "en", function(res)
            local gangsterText = makeGangsterSlang(res)
            sendTranslatedChat(prefixCmd, gangsterText)
        end)
    end)

    while true do
        wait(0)
        copas.step(0)
    end
end

-- Universal Server Message Interceptor
function sampev.onServerMessage(color, text)
    if not autoTrEnabled[0] then return end

    local rawText = cleanColorCodes(text)
    
    -- Filter Server System Notifications (Ignore MOTD, Server Infos, Announcements, and Global OOC)
    if rawText:find("^MOTD:") or rawText:find("^INFO:") or rawText:find("^%*%*%s+Server") or rawText:find("^%[%s*OOC%s*%]") then
        return
    end

    local sender, msg, channelLabel = nil, nil, "Chat"

    -- =========================================================
    -- A. RP Action Detection (* Player_Name action...)
    -- =========================================================
    if rawText:find("^%*%s+") and not rawText:find("mutters something") then
        sender, msg = rawText:match("^%*%s+([%w%s_]+)%s+(.+)$")
        if sender then
            channelLabel = "RP"
        end
    end

    -- =========================================================
    -- B. Generic Pattern Matcher (Handles 95%+ Server Formats)
    -- =========================================================
    if not sender then
        -- 1. Channel Keyword Detection (Radio/WT, Low/Whisper, Shout)
        local lowerText = rawText:lower()
        if lowerText:find("wt%-") or lowerText:find("%[radio%]") or lowerText:find("%(radio%)") then
            channelLabel = "WT"
        elseif lowerText:find("%(low%)") or lowerText:find("whispers:") or lowerText:find("whisper") then
            channelLabel = "Whisper"
        elseif lowerText:find("shouts:") or lowerText:find("berteriak") then
            channelLabel = "Shout"
        end

        -- 2. Clean Accent Tags, ID, and Symbols
        local cleanLine = rawText
            :gsub("%s*%([%w%s]+%s+Accent%)", "")  -- Remove Accent Tag
            :gsub("^%*%*%s+", "")                 -- Remove leading asterisks "**"
            :gsub("%s+%*%*$", "")                 -- Remove trailing asterisks "**"
            :gsub("^%[.-%]%s*", "")               -- Remove prefix bracket tags like [WT-1410]

        -- 3. Extract Sender & Message via First Colon Separator
        local rawSender, rawMsg = cleanLine:match("^([^:]+):%s*(.+)$")

        if rawSender and rawMsg then
            -- Strip Verbs from Sender Name
            rawSender = rawSender:gsub("%s+says%s*%(low%)", "")
                                 :gsub("%s+says%s*%(radio%)", "")
                                 :gsub("%s+says", "")
                                 :gsub("%s+shouts", "")
                                 :gsub("%s+berkata", "")
                                 :gsub("%s+berteriak", "")

            sender = rawSender:match("^%s*(.-)%s*$") -- Trim spaces
            msg = rawMsg
        end
    end

    -- =========================================================
    -- C. Translation Execution Process
    -- =========================================================
    if sender and msg and #msg > 0 then
        local currentLang = ffi.string(targetLangBuf)
        
        translateAsync(msg, currentLang, function(translatedMsg)
            if channelLabel == "RP" then
                sampAddChatMessage(string.format("{00E5FF}[TR %s - RP] {FFFFFF}* %s %s", currentLang:upper(), sender, translatedMsg), -1)
            else
                sampAddChatMessage(string.format("{00E5FF}[TR %s - %s] {FFFFFF}%s: %s", currentLang:upper(), channelLabel, sender, translatedMsg), -1)
            end
        end)
    end
end
