-- Dawn's Scriptbase
-- Universal/gamelist.lua
-- Dawn's own game scripts. They're listed in Other > Dawn native, and the game
-- detector uses PlaceIds / GameIds to find the one for the game you're in.
--
--   Id        must match the Id the game's script passes to Dawn.AddGame
--   Name      shown in the list
--   Script    repo path of the game's main.lua (spaces in the path are fine)
--   PlaceIds  place ids that count as this game
--   GameIds   universe ids that count as this game (optional)

return {
    {
        Id = "FleeTheFacility",
        Name = "Flee The Facility",
        Script = "Games/Flee The Facility/main.lua",
        PlaceIds = {893973440}
    },

    {
        Id = "BeAnSCPOrGuard",
        Name = "Be an SCP or Guard",
        Script = "Games/Be an SCP or Guard/main.lua",
        PlaceIds = {121461214257813},
        GameIds = {9655781693}
    },

    {
        Id = "DeadRails",
        Name = "Dead Rails",
        Script = "Games/Dead Rails/main.lua",
        PlaceIds = {116495829188952},
        GameIds = {7018190066} -- lobby and rounds
    },

    {
        Id = "SweepTheMoon",
        Name = "Sweep the Moon",
        Script = "Games/Sweep the Moon/main.lua",
        PlaceIds = {109576450376407, 104013333584382},
        GameIds = {10772543706} -- lobby and moons
    },

    {
        Id = "GutsAndBlackpowder",
        Name = "Guts & Blackpowder",
        Script = "Games/Guts and Blackpowder/main.lua",
        PlaceIds = {12334109280},
        GameIds = {4342047058}
    },

    {
        Id = "ADreamYouveHadBefore",
        Name = "A Dream You've Had Before",
        Script = "Games/A Dream Youve Had Before/main.lua",
        PlaceIds = {6209557373},
        GameIds = {2277167693}
    },

    {
        Id = "Crawlers",
        Name = "Evil Crawling Things",
        Script = "Games/Crawlers/main.lua",
        PlaceIds = {95651261712519},
        GameIds = {10773167150}
    },

    {
        Id = "EveryJump",
        Name = "Every Jump",
        Script = "Games/Every Jump/main.lua",
        PlaceIds = {73287158997743},
        GameIds = {9856360661}
    },

    {
        Id = "TheUnaffiliated",
        Name = "Linglox",
        Script = "Games/The Unaffiliated/main.lua",
        PlaceIds = {18961595456},
        GameIds = {6301368885}
    },

    {
        Id = "BlockTycoon",
        Name = "Block Tycoon",
        Script = "Games/Block Tycoon/main.lua",
        PlaceIds = {8317588085},
        GameIds = {3187798118}
    },

    {
        Id = "ParasiteTesting",
        Name = "Parasite Testing Redux",
        Script = "Games/Parasite Testing Redux/main.lua",
        PlaceIds = {107806182292192},
        GameIds = {9715286395}
    },

    {
        Id = "dingus",
        Name = "dingus",
        Script = "Games/dingus/main.lua",
        PlaceIds = {13924946576},
        GameIds = {4826476142}
    },

    {
        Id = "PassportPls",
        Name = "Passport Pls",
        Script = "Games/Passport Pls/main.lua",
        PlaceIds = {133056964866725},
        GameIds = {9792273312}
    },

    {
        Id = "GenericRP",
        Name = "generic roleplay gaem",
        Script = "Games/Generic Roleplay/main.lua",
        PlaceIds = {4598019433},
        GameIds = {1499870257}
    },

    {
        Id = "BlackHoleCore",
        Name = "Black Hole Core",
        Script = "Games/Black Hole Core/main.lua",
        PlaceIds = {12456158615},
        GameIds = {4380294826}
    },
    {
        Id = "LastLetter",
        Name = "Last Letter",
        Script = "Games/Last Letter/main.lua",
        PlaceIds = {129866685202296},
        GameIds = {7983308985}
    },
    {
        Id = "Survival",
        Name = "SURVIVAL",
        Script = "Games/SURVIVAL/main.lua",
        PlaceIds = {13977939077},
        GameIds = {3741075732}
    },
    {
        Id = "JobSite",
        Name = "Job Site",
        Script = "Games/Job Site/main.lua",
        PlaceIds = {18794863104},
        GameIds = {6170143659}
    },
    {
        Id = "ObbyThingamasilly",
        Name = "obby with a thingamasilly at the end!!",
        Script = "Games/Obby Thingamasilly/main.lua",
        PlaceIds = {99497171199324},
        GameIds = {8413523250}
    },
    {
        Id = "RustyPlane",
        Name = "Rusty Plane GAEM",
        Script = "Games/Rusty Plane/main.lua",
        PlaceIds = {107641262558740},
        GameIds = {7514151817}
    },
}
