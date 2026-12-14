local make_turkey = require("svd_turkey_prefab")
return Prefab("svdpower_turkey", function() return make_turkey("svdpower_turkey", false) end,
    { Asset("ANIM", "anim/perd.zip"), Asset("ANIM", "anim/svdpower_turkey_packed.zip") })
