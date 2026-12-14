local T = require("svd_locale").Text
local M = {}

function M.ValidName(name)
    if type(name) == "string" and name ~= "" then return name end
end

function M.InspectLine(inst)
    local owner = inst._svd_owner_id
    if inst._svd_owner_name == nil and owner ~= nil then
        for _, player in ipairs(AllPlayers or {}) do
            if player.userid == owner then
                inst._svd_owner_name = M.ValidName(player.name)
                break
            end
        end
    end
    return T("建造者：") .. (inst._svd_owner_name or T("未知"))
end

return M
