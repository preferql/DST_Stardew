-- Ranch rules for the design simulator and future server-side pens.
-- The caller owns the team save and must commit a hatch only once.
local R={
    starter_price=300,
    mutation=.005,
    egg_tags={egg=1},
    void_tags={egg=1,monster=1},
}
function R.TruffleChance(hearts)
    return .31+.02*math.max(0,math.min(5,hearts))
end
function R.CanBuyFirstEgg(team)
    return not (team.first_dino_egg or team.dinosaur)
end
function R.Hatch(team,species,roll)
    local chicken=species=="white" or species=="brown" or species=="blue" or species=="void"
    if not (chicken or species=="duck" or species=="dinosaur") then return end
    if species=="dinosaur" or (chicken and not team.dinosaur and (roll or math.random)()<R.mutation) then
        team.dinosaur=true
        return "dinosaur"
    end
    return species
end
return R
