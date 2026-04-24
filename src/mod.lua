print("MOD LOADER: Better French Translate loading")

local loc_fr_data ={

}

local function dump_localization()
    print("EML_INFO: Localization Dump Starting...")

    local res_list = game.assets.get_resources_by_type("keen::LocaTagCollectionResource")

    if not res_list then
        print("EML_ERROR: No localization resources found.")
        return
    end

    local dumped = {} -- avoid duplicates

    print("---- LOCALIZATION DUMP BEGIN ----")
    print("ID | LANGUAGE | TEXT")

    for _, res in pairs(res_list) do
        local loca = res.resource

        if loca and loca.tagCollections then
            for _, collection in pairs(loca.tagCollections) do
                local lang = collection.language or "UNKNOWN"

                if collection.tags then
                    for _, tag in pairs(collection.tags) do
                        if tag.id and tag.text then
                            local key = tag.id .. "_" .. lang

                            -- avoid duplicate prints
                            if not dumped[key] then
                                dumped[key] = true

                                -- sanitize text (remove line breaks for CSV readability)
                                local clean_text = tag.text
                                    :gsub("\n", "\\n")
                                    :gsub("\r", "")

                                print(tag.id .. " | " .. lang .. " | " .. clean_text)
                            end
                        end
                    end
                end
            end
        end
    end

    print("---- LOCALIZATION DUMP END ----")
    print("EML_INFO: Localization Dump Finished.")
end

local function apply_translation()
    print("EML_INFO: Applying better French translation...")

    local res_list = game.assets.get_resources_by_type("keen::LocaTagCollectionResource")
    if not res_list or #res_list == 0 then
        print("EML_ERROR: No localization resources found.")
        return
    end

    local localization = res_list[1].data
    local count = 0

    for _, loc in ipairs(localization.languages) do
        -- comment this if you don't need it
        print("Found language: " .. loc.language)
        if loc.language == "Fr_Fr" then
            local original_guid = game.guid.from_content_hash(loc.dataHash)
            local content = game.assets.get_content(original_guid)
            
            if content then
                local data = content:read_data():read_resource("keen::LocaTagCollectionResourceData")
                
                for _, tag in ipairs(data.tags) do
                    if loc_fr_data[tag.id.value] then
                        tag.text = loc_fr_data[tag.id.value]
                        count = count + 1
                    end
                end

                local new_buffer = buffer.create()
                new_buffer:write_resource("keen::LocaTagCollectionResourceData", data)
                loc.dataHash = game.guid.to_content_hash(game.assets.create_content(new_buffer).guid)
            end
        end
    end
    print("EML_INFO: French lines applied: " .. count)
end


-- uncomment this if you want to dump localization
-- dump_localization()

apply_translation()