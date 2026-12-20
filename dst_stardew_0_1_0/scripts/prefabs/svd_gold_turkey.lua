local make_turkey = require("svd_turkey_prefab")
return Prefab("svd_gold_turkey", function() return make_turkey("svd_gold_turkey", true) end,
    { Asset("ANIM", "anim/svd_goldcat.zip"), Asset("ANIM", "anim/svd_gold_turkey_packed.zip") })
