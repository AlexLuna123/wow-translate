-- WoWTranslate_API.lua
-- DLL communication via UnitXP interface
-- Handles async translation requests and polling
-- v0.13: Migrated to LibreTranslate (free, self-hosted) backend

WoWTranslate_API = {}

-- Internal state
local pendingRequests = {}
local dllAvailable = false
local requestCounter = 0
local pollFrame = nil
local activePendingCount = 0

-- Cache savings tracking (session-based, character count only - LibreTranslate is free)
local sessionCacheHits = 0
local sessionCacheChars = 0

-- Constants
local POLL_INTERVAL = 0.1  -- Poll every 100ms
local REQUEST_TIMEOUT = 30 -- Timeout requests after 30 seconds

-- ============================================================================
-- LUA 5.0 COMPATIBILITY
-- ============================================================================
-- strsplit is not available in WoW 1.12, implement it
local function strsplit(delimiter, text, limit)
    if not text then return nil end
    if not delimiter or delimiter == "" then return text end

    local result = {}
    local count = 0
    local start = 1
    local delimStart, delimEnd = string.find(text, delimiter, start, true)

    while delimStart do
        count = count + 1
        if limit and count >= limit then
            break
        end
        table.insert(result, string.sub(text, start, delimStart - 1))
        start = delimEnd + 1
        delimStart, delimEnd = string.find(text, delimiter, start, true)
    end

    table.insert(result, string.sub(text, start))
    return unpack(result)
end

-- ============================================================================
-- DLL STATUS FUNCTIONS
-- ============================================================================

-- Check if DLL is loaded and responding
function WoWTranslate_API.CheckDLL()
    if UnitXP then
        local success, result = pcall(function()
            return UnitXP("WoWTranslate", "ping")
        end)
        if success and result == "pong" then
            dllAvailable = true
            return true
        end
    end
    dllAvailable = false
    return false
end

-- Get DLL status
function WoWTranslate_API.IsAvailable()
    return dllAvailable
end

-- ============================================================================
-- CREDIT TRACKING - STUBBED (LibreTranslate is free, no credits needed)
-- ============================================================================

-- Always returns a "free" indicator
function WoWTranslate_API.GetCredits()
    return -1  -- -1 means "not applicable"
end

function WoWTranslate_API.GetCreditsFormatted()
    return "Free (LibreTranslate)"
end

function WoWTranslate_API.GetLastError()
    return nil
end

-- Credits are never low or exhausted with a self-hosted free service
function WoWTranslate_API.IsCreditsLow()
    return false
end

function WoWTranslate_API.IsCreditsExhausted()
    return false
end

function WoWTranslate_API.ShowCreditWarningIfNeeded()
    return false  -- Never needed
end

function WoWTranslate_API.ResetCreditState()
    -- No-op: no credit state to reset
end

-- Track a cache hit (saves bandwidth and CPU on LibreTranslate)
function WoWTranslate_API.TrackCacheHit(charCount)
    sessionCacheHits = sessionCacheHits + 1
    sessionCacheChars = sessionCacheChars + (charCount or 0)
end

-- Get cache savings for this session (character/hit count only, no dollar value)
function WoWTranslate_API.GetCacheSavings()
    return sessionCacheHits, sessionCacheChars, 0
end

-- Get cache savings as formatted string
function WoWTranslate_API.GetCacheSavingsFormatted()
    if sessionCacheHits == 0 then
        return "No cache hits yet"
    end
    return string.format("%d hits, %d chars saved", sessionCacheHits, sessionCacheChars)
end

-- No-op: kept for backward compat with config UI that calls this on panel open
function WoWTranslate_API.FetchCredits()
    return true
end

-- ============================================================================
-- DEMAND-BASED POLLING HELPERS
-- ============================================================================

-- Called when a new request is queued
local function OnRequestQueued()
    activePendingCount = activePendingCount + 1
    if not pollFrame then
        WoWTranslate_API.StartPolling()
    end
end

-- Called when a request completes or times out
local function OnRequestCompleted()
    activePendingCount = activePendingCount - 1
    if activePendingCount <= 0 then
        activePendingCount = 0
        WoWTranslate_API.StopPolling()
    end
end

-- ============================================================================
-- CONNECTION SETUP
-- ============================================================================

-- Set the LibreTranslate URL in the DLL.
-- Pass an empty string or nil to use the default http://127.0.0.1:5000
-- Pass a full URL like "http://192.168.1.5:5000" for a remote instance.
function WoWTranslate_API.SetKey(urlOrKey)
    if not dllAvailable then
        return false, "DLL not available"
    end

    -- Use empty string to signal "default localhost"
    local url = urlOrKey or ""

    local success, result = pcall(function()
        return UnitXP("WoWTranslate", "setkey", url)
    end)

    if success then
        if result == "ok" then
            return true
        elseif result and string.find(result, "error|") then
            local errorMsg = string.sub(result, 7)
            return false, errorMsg
        else
            return true
        end
    else
        return false, result
    end
end

-- ============================================================================
-- TRANSLATION FUNCTIONS
-- ============================================================================

-- Request an async translation (incoming: zh -> en by default)
-- callback(translation, error) will be called when complete
function WoWTranslate_API.Translate(text, callback)
    if not dllAvailable then
        if callback then callback(nil, "DLL not available") end
        return false
    end

    if not text or text == "" then
        if callback then callback(nil, "Empty text") end
        return false
    end

    requestCounter = requestCounter + 1
    local requestId = tostring(requestCounter)

    pendingRequests[requestId] = {
        callback = callback,
        text = text,
        timestamp = GetTime()
    }

    local fromLang = WoWTranslateDB and WoWTranslateDB.incomingFromLang or "zh"
    local toLang   = WoWTranslateDB and WoWTranslateDB.incomingToLang   or "en"
    local success, err = pcall(function()
        UnitXP("WoWTranslate", "translate_async", requestId, text, fromLang, toLang)
    end)

    if not success then
        pendingRequests[requestId] = nil
        if callback then callback(nil, "DLL call failed: " .. tostring(err)) end
        return false
    end

    OnRequestQueued()
    return true, requestId
end

-- ============================================================================
-- POLLING SYSTEM
-- ============================================================================

-- Poll DLL for completed translations
-- Response format from DLL: "requestId|translation|error"
-- (No credits field — LibreTranslate is free)
local function PollTranslations()
    if not dllAvailable then return end

    local success, result = pcall(function()
        return UnitXP("WoWTranslate", "poll")
    end)

    if success and result and result ~= "" then
        local firstPipe = string.find(result, "|", 1, true)
        if firstPipe then
            local requestId  = string.sub(result, 1, firstPipe - 1)
            local remainder  = string.sub(result, firstPipe + 1)

            -- Find the second pipe to split translation | error
            local secondPipe = string.find(remainder, "|", 1, true)
            local translation, err

            if secondPipe then
                translation = string.sub(remainder, 1, secondPipe - 1)
                err         = string.sub(remainder, secondPipe + 1)
            else
                translation = remainder
                err = ""
            end

            if requestId and pendingRequests[requestId] then
                local req = pendingRequests[requestId]
                pendingRequests[requestId] = nil
                OnRequestCompleted()

                if req.callback then
                    if err and err ~= "" then
                        req.callback(nil, err)
                    else
                        req.callback(translation, nil)
                    end
                end
            end
        end
    end

    -- Cleanup timed-out requests
    local now = GetTime()
    for id, req in pairs(pendingRequests) do
        if now - req.timestamp > REQUEST_TIMEOUT then
            pendingRequests[id] = nil
            OnRequestCompleted()
            if req.callback then
                req.callback(nil, "Request timed out")
            end
        end
    end
end

-- Start the polling frame
function WoWTranslate_API.StartPolling()
    if pollFrame then return end

    pollFrame = CreateFrame("Frame")
    local elapsed = 0

    pollFrame:SetScript("OnUpdate", function()
        elapsed = elapsed + arg1
        if elapsed >= POLL_INTERVAL then
            elapsed = 0
            PollTranslations()
        end
    end)
end

-- Stop the polling frame
function WoWTranslate_API.StopPolling()
    if pollFrame then
        pollFrame:SetScript("OnUpdate", nil)
        pollFrame = nil
    end
end

-- ============================================================================
-- OUTGOING TRANSLATION (English -> Chinese)
-- ============================================================================

-- Request an async outgoing translation (en -> zh)
-- callback(translation, error) will be called when complete
function WoWTranslate_API.TranslateOutgoing(text, callback)
    if not dllAvailable then
        if callback then callback(nil, "DLL not available") end
        return false
    end

    if not text or text == "" then
        if callback then callback(nil, "Empty text") end
        return false
    end

    requestCounter = requestCounter + 1
    local requestId = "out_" .. tostring(requestCounter)

    pendingRequests[requestId] = {
        callback = callback,
        text = text,
        timestamp = GetTime()
    }

    local fromLang = WoWTranslateDB and WoWTranslateDB.outgoingFromLang or "en"
    local toLang   = WoWTranslateDB and WoWTranslateDB.outgoingToLang   or "zh"
    local success, err = pcall(function()
        UnitXP("WoWTranslate", "translate_async", requestId, text, fromLang, toLang)
    end)

    if not success then
        pendingRequests[requestId] = nil
        if callback then callback(nil, "DLL call failed: " .. tostring(err)) end
        return false
    end

    OnRequestQueued()
    return true, requestId
end

-- ============================================================================
-- DEBUG FUNCTIONS
-- ============================================================================

function WoWTranslate_API.GetPendingCount()
    local count = 0
    for _ in pairs(pendingRequests) do
        count = count + 1
    end
    return count
end

function WoWTranslate_API.GetPendingRequests()
    local info = {}
    local now = GetTime()
    for id, req in pairs(pendingRequests) do
        table.insert(info, {
            id = id,
            text = req.text,
            age = now - req.timestamp
        })
    end
    return info
end
