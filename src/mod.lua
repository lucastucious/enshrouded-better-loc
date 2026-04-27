print("MOD LOADER: Better French Translate loading")

local loc_data = nil

local function parse_version(version)
    if not version then
        return {
            build = 0,
            branch = "unknown",
            date = "unknown"
        }
    end

    local build = tonumber(version:match("^(%d+)")) or 0
    local branch = version:match("branches/([^|]+)") or "unknown"
    local date = version:match("(%d%d%d%d%-%d%d%-%d%d)") or "unknown"

    branch = branch:gsub("[^%w_%-]", "_")
    date = date:gsub("[^%w_%-]", "_")

    return {
        build = build,
        branch = branch,
        date = date
    }
end

local function sanitize_filename_part(value)
    value = tostring(value or "unknown")
    return (value:gsub("[^%w_%-]", "_"))
end

local function json_escape(str)
    str = tostring(str or "")

    return (str:gsub('[%z\1-\31\\"]', function(c)
        if c == "\\" then
            return "\\\\"
        elseif c == '"' then
            return '\\"'
        elseif c == "\b" then
            return "\\b"
        elseif c == "\f" then
            return "\\f"
        elseif c == "\n" then
            return "\\n"
        elseif c == "\r" then
            return "\\r"
        elseif c == "\t" then
            return "\\t"
        else
            return string.format("\\u%04X", c:byte())
        end
    end))
end

local function json_quote(str)
    return '"' .. json_escape(str) .. '"'
end

local function sorted_keys(map)
    local keys = {}
    for k in pairs(map or {}) do
        table.insert(keys, k)
    end

    table.sort(keys, function(a, b)
        local na, nb = tonumber(a), tonumber(b)
        if na and nb and na ~= nb then
            return na < nb
        end
        return tostring(a) < tostring(b)
    end)

    return keys
end

local function to_json(data)
    local lines = {}
    local version = data.version or {}
    local entries = data.entries or {}
    local ids = sorted_keys(entries)

    table.insert(lines, "{")
    table.insert(lines, '  "version": {')
    table.insert(lines, '    "build": ' .. tostring(version.build or 0) .. ',')
    table.insert(lines, '    "branch": ' .. json_quote(version.branch or "unknown") .. ',')
    table.insert(lines, '    "date": ' .. json_quote(version.date or "unknown"))
    table.insert(lines, '  },')
    table.insert(lines, '  "language": ' .. json_quote(data.language or "UNKNOWN") .. ',')
    table.insert(lines, '  "entries": {')

    for index, id in ipairs(ids) do
        local comma = (index < #ids) and "," or ""
        table.insert(lines, '    ' .. json_quote(id) .. ': ' .. json_quote(entries[id]) .. comma)
    end

    table.insert(lines, '  }')
    table.insert(lines, '}')

    return table.concat(lines, "\n")
end

local function utf8_from_codepoint(cp)
    if cp <= 0x7F then
        return string.char(cp)
    elseif cp <= 0x7FF then
        local b1 = 0xC0 + math.floor(cp / 0x40)
        local b2 = 0x80 + (cp % 0x40)
        return string.char(b1, b2)
    elseif cp <= 0xFFFF then
        local b1 = 0xE0 + math.floor(cp / 0x1000)
        local b2 = 0x80 + (math.floor(cp / 0x40) % 0x40)
        local b3 = 0x80 + (cp % 0x40)
        return string.char(b1, b2, b3)
    elseif cp <= 0x10FFFF then
        local b1 = 0xF0 + math.floor(cp / 0x40000)
        local b2 = 0x80 + (math.floor(cp / 0x1000) % 0x40)
        local b3 = 0x80 + (math.floor(cp / 0x40) % 0x40)
        local b4 = 0x80 + (cp % 0x40)
        return string.char(b1, b2, b3, b4)
    end

    return ""
end

local function json_unescape(str)
    return (str:gsub('\\u(%x%x%x%x)', function(hex)
            return utf8_from_codepoint(tonumber(hex, 16) or 0)
        end)
        :gsub('\\"', '"')
        :gsub('\\\\', '\\')
        :gsub('\\/', '/')
        :gsub('\\b', '\b')
        :gsub('\\f', '\f')
        :gsub('\\n', '\n')
        :gsub('\\r', '\r')
        :gsub('\\t', '\t'))
end

local function json_decode(text)
    local i = 1
    local len = #text

    local function peek()
        return text:sub(i, i)
    end

    local function next_char()
        local ch = text:sub(i, i)
        i = i + 1
        return ch
    end

    local function skip_ws()
        while i <= len do
            local ch = peek()
            if ch == " " or ch == "\n" or ch == "\r" or ch == "\t" then
                i = i + 1
            else
                break
            end
        end
    end

    local parse_value

    local function parse_string()
        if next_char() ~= '"' then
            error("Expected string")
        end

        local buf = {}
        while i <= len do
            local ch = next_char()
            if ch == '"' then
                return table.concat(buf)
            elseif ch == '\\' then
                local esc = next_char()
                if esc == '"' then
                    table.insert(buf, '"')
                elseif esc == '\\' then
                    table.insert(buf, '\\')
                elseif esc == '/' then
                    table.insert(buf, '/')
                elseif esc == 'b' then
                    table.insert(buf, '\b')
                elseif esc == 'f' then
                    table.insert(buf, '\f')
                elseif esc == 'n' then
                    table.insert(buf, '\n')
                elseif esc == 'r' then
                    table.insert(buf, '\r')
                elseif esc == 't' then
                    table.insert(buf, '\t')
                elseif esc == 'u' then
                    local hex = text:sub(i, i + 3)
                    if #hex < 4 or not hex:match("^%x%x%x%x$") then
                        error("Invalid unicode escape")
                    end
                    i = i + 4
                    table.insert(buf, utf8_from_codepoint(tonumber(hex, 16) or 0))
                else
                    error("Invalid escape sequence")
                end
            else
                table.insert(buf, ch)
            end
        end

        error("Unterminated string")
    end

    local function parse_number()
        local start = i
        local ch = peek()
        if ch == '-' then
            i = i + 1
        end

        while peek():match("%d") do
            i = i + 1
        end

        if peek() == '.' then
            i = i + 1
            while peek():match("%d") do
                i = i + 1
            end
        end

        local exp = peek()
        if exp == 'e' or exp == 'E' then
            i = i + 1
            local sign = peek()
            if sign == '+' or sign == '-' then
                i = i + 1
            end
            while peek():match("%d") do
                i = i + 1
            end
        end

        local num = tonumber(text:sub(start, i - 1))
        if num == nil then
            error("Invalid number")
        end
        return num
    end

    local function parse_array()
        local arr = {}
        next_char() -- [
        skip_ws()
        if peek() == ']' then
            i = i + 1
            return arr
        end

        while true do
            skip_ws()
            table.insert(arr, parse_value())
            skip_ws()
            local ch = next_char()
            if ch == ']' then
                return arr
            elseif ch ~= ',' then
                error("Expected ',' or ']'")
            end
        end
    end

    local function parse_object()
        local obj = {}
        next_char() -- {
        skip_ws()
        if peek() == '}' then
            i = i + 1
            return obj
        end

        while true do
            skip_ws()
            local key = parse_string()
            skip_ws()
            if next_char() ~= ':' then
                error("Expected ':' after object key")
            end
            skip_ws()
            obj[key] = parse_value()
            skip_ws()
            local ch = next_char()
            if ch == '}' then
                return obj
            elseif ch ~= ',' then
                error("Expected ',' or '}'")
            end
        end
    end

    function parse_value()
        skip_ws()
        local ch = peek()
        if ch == '"' then
            return parse_string()
        elseif ch == '{' then
            return parse_object()
        elseif ch == '[' then
            return parse_array()
        elseif ch == '-' or ch:match("%d") then
            return parse_number()
        elseif text:sub(i, i + 3) == "true" then
            i = i + 4
            return true
        elseif text:sub(i, i + 4) == "false" then
            i = i + 5
            return false
        elseif text:sub(i, i + 3) == "null" then
            i = i + 4
            return nil
        end

        error("Unexpected JSON token")
    end

    local result = parse_value()
    skip_ws()

    if i <= len then
        local remaining = text:sub(i):match("^%s*(.*)$")
        if remaining and remaining ~= "" then
            error("Trailing data in JSON")
        end
    end

    return result
end

local function dump_localization()
    print("EML_INFO: JSON Localization Dump Starting...")

    local res_list = game.assets.get_resources_by_type("keen::LocaTagCollectionResource")
    if not res_list or #res_list == 0 then
        print("EML_ERROR: No localization resources found.")
        return
    end

    local version_info = parse_version(game.version)
    local localization = res_list[1].data

    for _, loc in ipairs(localization.languages) do
        local lang = loc.language or "UNKNOWN"
        local safe_lang = sanitize_filename_part(lang)

        local original_guid = game.guid.from_content_hash(loc.dataHash)
        local content = game.assets.get_content(original_guid)

        if content then
            local reader = content:read_data()
            local data = reader:read_resource("keen::LocaTagCollectionResourceData")

            local entries = {}
            local entry_count = 0

            for _, tag in ipairs(data.tags) do
                local id = tag.id and tag.id.value
                local text = tag.text

                if id and text and text ~= "" then
                    id = tostring(id)
                    if entries[id] == nil then
                        entries[id] = text
                        entry_count = entry_count + 1
                    end
                end
            end

            local json_data = {
                version = version_info,
                language = lang,
                entries = entries,
            }

            local json_string = to_json(json_data)
            local filename = "localization/" .. safe_lang .. ".json"

            io.export(filename, json_string)
            print("Exported: " .. filename .. " (" .. entry_count .. " entries)")
        end
    end

    print("EML_INFO: JSON Localization Dump Finished.")
end

local function load_loc(lang)
    local current_version = parse_version(game.version)
    local filename = "src/" .. sanitize_filename_part(lang) .. ".json"

    -- print("EML_LOG: trying to read " .. filename)

    local raw_loc = io.read_to_string(filename)
    if not raw_loc then
        print("EML_ERROR: Could not read localization file: " .. filename)
        return nil
    end

    local ok, decoded = pcall(json_decode, raw_loc)
    if not ok then
        print("EML_ERROR: Failed to parse JSON file: " .. filename)
        print("EML_ERROR: " .. tostring(decoded))
        return nil
    end

    if decoded and decoded.version and decoded.version.build and decoded.version.build ~= current_version.build then
        print(
            "EML_WARNING: Localization build " .. tostring(decoded.version.build) ..
            " differs from game build " .. tostring(current_version.build) ..
            " for " .. lang
        )
    end

    return decoded
end

local function apply_translation(lang)
    print("EML_INFO: Applying translation...")

    local res_list = game.assets.get_resources_by_type("keen::LocaTagCollectionResource")
    if not res_list or #res_list == 0 then
        print("EML_ERROR: No localization resources found.")
        return
    end

    loc_data = load_loc(lang)
    if not loc_data or not loc_data.entries then
        print("EML_ERROR: " .. lang .. " localization data is missing or invalid.")
        return
    end

    local localization = res_list[1].data
    local count = 0

    for _, loc in ipairs(localization.languages) do
        if loc.language == lang then
            print("EML_LOG: applying loc for " .. lang)
            local original_guid = game.guid.from_content_hash(loc.dataHash)
            local content = game.assets.get_content(original_guid)

            if content then
                local data = content:read_data():read_resource("keen::LocaTagCollectionResourceData")

                for _, tag in ipairs(data.tags) do
                    local tag_id = tag.id and tag.id.value and tostring(tag.id.value)
                    if tag_id and loc_data.entries[tag_id] then
                        tag.text = loc_data.entries[tag_id]
                        count = count + 1
                    end
                end

                local new_buffer = buffer.create()
                new_buffer:write_resource("keen::LocaTagCollectionResourceData", data)
                loc.dataHash = game.guid.to_content_hash(game.assets.create_content(new_buffer).guid)
            end
        end
    end

    print("EML_INFO: " .. lang .. " lines applied: " .. count)
end

-- uncomment this if you want to dump localization
--dump_localization()

apply_translation("Fr_Fr")
