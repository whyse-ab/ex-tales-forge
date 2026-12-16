# Captured from TalesForge.CharacterCreationScenarios.outputs/0 before round 1b.
# Characterization fixture: regenerate only for an intended behaviour change.
%{
  merge: %{
    %{} => %{
      "coins" => %{"gold" => 1},
      "name" => "x",
      "ocean" => %{"openness" => 1},
      "skills" => %{"arcana" => 2, "stealth" => 4},
      "stats" => %{"DEX" => 12, "STR" => 10}
    },
    %{"skills" => "none"} => %{
      "coins" => %{"gold" => 1},
      "name" => "x",
      "ocean" => %{"openness" => 1},
      "skills" => "none",
      "stats" => %{"DEX" => 12, "STR" => 10}
    },
    %{"stats" => nil} => %{
      "coins" => %{"gold" => 1},
      "name" => "x",
      "ocean" => %{"openness" => 1},
      "skills" => %{"arcana" => 2, "stealth" => 4},
      "stats" => nil
    },
    %{"skills" => %{"arcana" => 0, "history" => 1}, "stats" => %{"STR" => 14}} => %{
      "coins" => %{"gold" => 1},
      "name" => "x",
      "ocean" => %{"openness" => 1},
      "skills" => %{"history" => 1, "stealth" => 4},
      "stats" => %{"DEX" => 12, "STR" => 14}
    },
    %{
      "coins" => %{"silver" => 2},
      "name" => "y",
      "ocean" => %{"neuroticism" => -1}
    } => %{
      "coins" => %{"silver" => 2},
      "name" => "y",
      "ocean" => %{"neuroticism" => -1, "openness" => 1},
      "skills" => %{"arcana" => 2, "stealth" => 4},
      "stats" => %{"DEX" => 12, "STR" => 10}
    }
  },
  derive: %{
    {%{}, 1} => %{
      "coins" => %{"copper" => 0, "gold" => 1, "silver" => 0},
      "concerns" => [
        %{
          "focus" => "wages",
          "priority" => 5,
          "text" => "Get paid for the week's work"
        }
      ],
      "maslow" => "safety",
      "ocean" => %{
        "agreeableness" => 4,
        "conscientiousness" => 6,
        "extraversion" => 4,
        "neuroticism" => 5,
        "openness" => 5
      },
      "skills" => %{"climbing" => 8, "survival" => 4, "unarmed_combat" => 8},
      "stats" => %{
        "CHA" => 11,
        "CON" => 9,
        "DEX" => 11,
        "INT" => 10,
        "STR" => 10,
        "WIS" => 11
      }
    },
    {%{}, 7} => %{
      "coins" => %{"copper" => 0, "gold" => 1, "silver" => 0},
      "concerns" => [
        %{
          "focus" => "wages",
          "priority" => 5,
          "text" => "Get paid for the week's work"
        }
      ],
      "maslow" => "safety",
      "ocean" => %{
        "agreeableness" => 5,
        "conscientiousness" => 4,
        "extraversion" => 5,
        "neuroticism" => 5,
        "openness" => 4
      },
      "skills" => %{"climbing" => 8, "survival" => 4, "unarmed_combat" => 8},
      "stats" => %{
        "CHA" => 9,
        "CON" => 11,
        "DEX" => 10,
        "INT" => 11,
        "STR" => 9,
        "WIS" => 10
      }
    },
    {%{}, 99} => %{
      "coins" => %{"copper" => 0, "gold" => 1, "silver" => 0},
      "concerns" => [
        %{
          "focus" => "wages",
          "priority" => 5,
          "text" => "Get paid for the week's work"
        }
      ],
      "maslow" => "safety",
      "ocean" => %{
        "agreeableness" => 4,
        "conscientiousness" => 6,
        "extraversion" => 4,
        "neuroticism" => 6,
        "openness" => 4
      },
      "skills" => %{"climbing" => 8, "survival" => 4, "unarmed_combat" => 8},
      "stats" => %{
        "CHA" => 10,
        "CON" => 9,
        "DEX" => 11,
        "INT" => 9,
        "STR" => 10,
        "WIS" => 9
      }
    },
    {%{"occupation" => "innkeep"}, 1} => %{
      "coins" => %{"copper" => 0, "gold" => 1, "silver" => 0},
      "concerns" => [
        %{
          "focus" => "regulars",
          "priority" => 5,
          "text" => "Keep the inn full and the regulars safe"
        }
      ],
      "maslow" => "belonging",
      "ocean" => %{
        "agreeableness" => 5,
        "conscientiousness" => 7,
        "extraversion" => 6,
        "neuroticism" => 5,
        "openness" => 5
      },
      "skills" => %{"etiquette" => 4, "insight" => 8, "persuasion" => 8},
      "stats" => %{
        "CHA" => 11,
        "CON" => 9,
        "DEX" => 11,
        "INT" => 10,
        "STR" => 10,
        "WIS" => 11
      }
    },
    {%{"occupation" => "innkeep"}, 7} => %{
      "coins" => %{"copper" => 0, "gold" => 1, "silver" => 0},
      "concerns" => [
        %{
          "focus" => "regulars",
          "priority" => 5,
          "text" => "Keep the inn full and the regulars safe"
        }
      ],
      "maslow" => "belonging",
      "ocean" => %{
        "agreeableness" => 6,
        "conscientiousness" => 5,
        "extraversion" => 7,
        "neuroticism" => 5,
        "openness" => 4
      },
      "skills" => %{"etiquette" => 4, "insight" => 8, "persuasion" => 8},
      "stats" => %{
        "CHA" => 9,
        "CON" => 11,
        "DEX" => 10,
        "INT" => 11,
        "STR" => 9,
        "WIS" => 10
      }
    },
    {%{"occupation" => "innkeep"}, 99} => %{
      "coins" => %{"copper" => 0, "gold" => 1, "silver" => 0},
      "concerns" => [
        %{
          "focus" => "regulars",
          "priority" => 5,
          "text" => "Keep the inn full and the regulars safe"
        }
      ],
      "maslow" => "belonging",
      "ocean" => %{
        "agreeableness" => 5,
        "conscientiousness" => 7,
        "extraversion" => 6,
        "neuroticism" => 6,
        "openness" => 4
      },
      "skills" => %{"etiquette" => 4, "insight" => 8, "persuasion" => 8},
      "stats" => %{
        "CHA" => 10,
        "CON" => 9,
        "DEX" => 11,
        "INT" => 9,
        "STR" => 10,
        "WIS" => 9
      }
    },
    {%{"class" => "scholar", "race" => nil, "standing" => "underclass"}, 1} => %{
      "coins" => %{"copper" => 0, "gold" => 0, "silver" => 5},
      "concerns" => [
        %{
          "focus" => "survival",
          "priority" => 7,
          "text" => "Find food and a roof for the week"
        },
        %{
          "focus" => "wages",
          "priority" => 5,
          "text" => "Get paid for the week's work"
        }
      ],
      "maslow" => "safety",
      "ocean" => %{
        "agreeableness" => 4,
        "conscientiousness" => 6,
        "extraversion" => 4,
        "neuroticism" => 5,
        "openness" => 5
      },
      "skills" => %{
        "arcana" => 3,
        "climbing" => 8,
        "history" => 3,
        "insight" => 3,
        "survival" => 4,
        "unarmed_combat" => 8
      },
      "stats" => %{
        "CHA" => 11,
        "CON" => 9,
        "DEX" => 11,
        "INT" => 12,
        "STR" => 10,
        "WIS" => 12
      }
    },
    {%{"class" => "scholar", "race" => nil, "standing" => "underclass"}, 7} => %{
      "coins" => %{"copper" => 0, "gold" => 0, "silver" => 5},
      "concerns" => [
        %{
          "focus" => "survival",
          "priority" => 7,
          "text" => "Find food and a roof for the week"
        },
        %{
          "focus" => "wages",
          "priority" => 5,
          "text" => "Get paid for the week's work"
        }
      ],
      "maslow" => "safety",
      "ocean" => %{
        "agreeableness" => 5,
        "conscientiousness" => 4,
        "extraversion" => 5,
        "neuroticism" => 5,
        "openness" => 4
      },
      "skills" => %{
        "arcana" => 3,
        "climbing" => 8,
        "history" => 3,
        "insight" => 3,
        "survival" => 4,
        "unarmed_combat" => 8
      },
      "stats" => %{
        "CHA" => 9,
        "CON" => 11,
        "DEX" => 10,
        "INT" => 13,
        "STR" => 9,
        "WIS" => 11
      }
    },
    {%{"class" => "scholar", "race" => nil, "standing" => "underclass"}, 99} => %{
      "coins" => %{"copper" => 0, "gold" => 0, "silver" => 5},
      "concerns" => [
        %{
          "focus" => "survival",
          "priority" => 7,
          "text" => "Find food and a roof for the week"
        },
        %{
          "focus" => "wages",
          "priority" => 5,
          "text" => "Get paid for the week's work"
        }
      ],
      "maslow" => "safety",
      "ocean" => %{
        "agreeableness" => 4,
        "conscientiousness" => 6,
        "extraversion" => 4,
        "neuroticism" => 6,
        "openness" => 4
      },
      "skills" => %{
        "arcana" => 3,
        "climbing" => 8,
        "history" => 3,
        "insight" => 3,
        "survival" => 4,
        "unarmed_combat" => 8
      },
      "stats" => %{
        "CHA" => 10,
        "CON" => 9,
        "DEX" => 11,
        "INT" => 11,
        "STR" => 10,
        "WIS" => 10
      }
    },
    {%{
       "occupation" => "prospector",
       "race" => "dwarf",
       "standing" => "nobility"
     }, 1} => %{
      "coins" => %{"copper" => 0, "gold" => 52, "silver" => 0},
      "concerns" => [
        %{
          "focus" => "profit",
          "priority" => 5,
          "text" => "Strike a vein worth the digging"
        }
      ],
      "maslow" => "physiological",
      "ocean" => %{
        "agreeableness" => 2,
        "conscientiousness" => 8,
        "extraversion" => 4,
        "neuroticism" => 4,
        "openness" => 5
      },
      "skills" => %{
        "climbing" => 8,
        "melee_combat" => 4,
        "survival" => 8,
        "tracking" => 4
      },
      "stats" => %{
        "CHA" => 10,
        "CON" => 11,
        "DEX" => 11,
        "INT" => 10,
        "STR" => 11,
        "WIS" => 11
      }
    },
    {%{
       "occupation" => "prospector",
       "race" => "dwarf",
       "standing" => "nobility"
     }, 7} => %{
      "coins" => %{"copper" => 0, "gold" => 52, "silver" => 0},
      "concerns" => [
        %{
          "focus" => "profit",
          "priority" => 5,
          "text" => "Strike a vein worth the digging"
        }
      ],
      "maslow" => "physiological",
      "ocean" => %{
        "agreeableness" => 3,
        "conscientiousness" => 6,
        "extraversion" => 5,
        "neuroticism" => 4,
        "openness" => 4
      },
      "skills" => %{
        "climbing" => 8,
        "melee_combat" => 4,
        "survival" => 8,
        "tracking" => 4
      },
      "stats" => %{
        "CHA" => 8,
        "CON" => 13,
        "DEX" => 10,
        "INT" => 11,
        "STR" => 10,
        "WIS" => 10
      }
    },
    {%{
       "occupation" => "prospector",
       "race" => "dwarf",
       "standing" => "nobility"
     }, 99} => %{
      "coins" => %{"copper" => 0, "gold" => 52, "silver" => 0},
      "concerns" => [
        %{
          "focus" => "profit",
          "priority" => 5,
          "text" => "Strike a vein worth the digging"
        }
      ],
      "maslow" => "physiological",
      "ocean" => %{
        "agreeableness" => 2,
        "conscientiousness" => 8,
        "extraversion" => 4,
        "neuroticism" => 5,
        "openness" => 4
      },
      "skills" => %{
        "climbing" => 8,
        "melee_combat" => 4,
        "survival" => 8,
        "tracking" => 4
      },
      "stats" => %{
        "CHA" => 9,
        "CON" => 11,
        "DEX" => 11,
        "INT" => 9,
        "STR" => 11,
        "WIS" => 9
      }
    },
    {%{
       "class" => "ranger",
       "occupation" => "hunter",
       "race" => "elf",
       "seniority" => "master"
     }, 1} => %{
      "coins" => %{"copper" => 0, "gold" => 1, "silver" => 0},
      "concerns" => [
        %{
          "focus" => "food",
          "priority" => 5,
          "text" => "Bring home enough meat for the winter"
        }
      ],
      "maslow" => "physiological",
      "ocean" => %{
        "agreeableness" => 3,
        "conscientiousness" => 8,
        "extraversion" => 2,
        "neuroticism" => 4,
        "openness" => 7
      },
      "skills" => %{
        "ranged_combat" => 12,
        "stealth" => 6,
        "survival" => 6,
        "tracking" => 12
      },
      "stats" => %{
        "CHA" => 11,
        "CON" => 8,
        "DEX" => 15,
        "INT" => 11,
        "STR" => 10,
        "WIS" => 12
      }
    },
    {%{
       "class" => "ranger",
       "occupation" => "hunter",
       "race" => "elf",
       "seniority" => "master"
     }, 7} => %{
      "coins" => %{"copper" => 0, "gold" => 1, "silver" => 0},
      "concerns" => [
        %{
          "focus" => "food",
          "priority" => 5,
          "text" => "Bring home enough meat for the winter"
        }
      ],
      "maslow" => "physiological",
      "ocean" => %{
        "agreeableness" => 4,
        "conscientiousness" => 6,
        "extraversion" => 3,
        "neuroticism" => 4,
        "openness" => 6
      },
      "skills" => %{
        "ranged_combat" => 12,
        "stealth" => 6,
        "survival" => 6,
        "tracking" => 12
      },
      "stats" => %{
        "CHA" => 9,
        "CON" => 10,
        "DEX" => 14,
        "INT" => 12,
        "STR" => 9,
        "WIS" => 11
      }
    },
    {%{
       "class" => "ranger",
       "occupation" => "hunter",
       "race" => "elf",
       "seniority" => "master"
     }, 99} => %{
      "coins" => %{"copper" => 0, "gold" => 1, "silver" => 0},
      "concerns" => [
        %{
          "focus" => "food",
          "priority" => 5,
          "text" => "Bring home enough meat for the winter"
        }
      ],
      "maslow" => "physiological",
      "ocean" => %{
        "agreeableness" => 3,
        "conscientiousness" => 8,
        "extraversion" => 2,
        "neuroticism" => 5,
        "openness" => 6
      },
      "skills" => %{
        "ranged_combat" => 12,
        "stealth" => 6,
        "survival" => 6,
        "tracking" => 12
      },
      "stats" => %{
        "CHA" => 10,
        "CON" => 8,
        "DEX" => 15,
        "INT" => 10,
        "STR" => 10,
        "WIS" => 10
      }
    }
  },
  drafts: %{
    "default" => %{
      validate: {:error, [name: "type a name"]},
      finalize: {:error, [name: "type a name"]},
      draft: %TalesForge.Characters.Creation.Draft{
        adventure_id: "tin_valley",
        seed_key: "g-default",
        name: "",
        race: "human",
        class: "none",
        occupation: "laborer",
        model: "point_buy",
        base_stats: %{
          "CHA" => 12,
          "CON" => 12,
          "DEX" => 12,
          "INT" => 12,
          "STR" => 12,
          "WIS" => 12
        },
        rolled_stats: nil,
        rerolls_left: 0,
        text_labels: nil,
        approved: false,
        race_picks: ["STR", "DEX"],
        skills: %{
          "climbing" => 5,
          "dodge" => 4,
          "lockpicking" => 4,
          "melee_combat" => 4,
          "ranged_combat" => 1,
          "survival" => 5,
          "unarmed_combat" => 4
        },
        edited: MapSet.new([]),
        conversation: nil,
        adjustments: %TalesForge.Characters.Creation.Adjustments.Net{
          stats: %{},
          ocean: %{}
        },
        parts: %{},
        declined: %{},
        reasked: nil,
        cleared: [],
        filled_at: nil
      },
      final_stats: %{
        "CHA" => 12,
        "CON" => 12,
        "DEX" => 13,
        "INT" => 12,
        "STR" => 13,
        "WIS" => 12
      },
      race_modifiers: %{"DEX" => 1, "STR" => 1},
      points_left: 3,
      free_skills: %{"climbing" => 2, "survival" => 1, "unarmed_combat" => 2},
      skill_levels: %{
        "climbing" => 5,
        "dodge" => 4,
        "lockpicking" => 4,
        "melee_combat" => 4,
        "ranged_combat" => 1,
        "survival" => 5,
        "unarmed_combat" => 4
      },
      skill_budget: 30,
      skill_points_spent: 30,
      signature_skills: [],
      suggested: %{
        "climbing" => 5,
        "dodge" => 4,
        "lockpicking" => 4,
        "melee_combat" => 4,
        "ranged_combat" => 1,
        "survival" => 5,
        "unarmed_combat" => 4
      }
    },
    "dwarf warrior rolled" => %{
      validate: :ok,
      finalize:
        {:ok,
         %{
           "class" => "warrior",
           "coins" => %{"copper" => 0, "gold" => 1, "silver" => 0},
           "concerns" => [
             %{
               "focus" => "survival",
               "priority" => 5,
               "text" => "Come home from the next campaign"
             }
           ],
           "creation" => %{
             "base_stats" => %{
               "CHA" => 15,
               "CON" => 15,
               "DEX" => 11,
               "INT" => 12,
               "STR" => 12,
               "WIS" => 11
             },
             "derive" => %{
               "occupation" => "soldier",
               "seniority" => "apprentice",
               "standing" => "commoner"
             },
             "model" => "stat_roll",
             "occupation" => "soldier",
             "points_spent" => 76,
             "race_picks" => [],
             "seed_key" => "g-roll",
             "skill_choices" => %{
               "deception" => 5,
               "etiquette" => 3,
               "intimidation" => 5,
               "ranged_combat" => 5,
               "survival" => 5,
               "tactics" => 5
             },
             "skill_points_spent" => 28
           },
           "id" => "pc_brokk",
           "inventory" => [
             %{
               "copper_value" => 30,
               "id" => "travel_cloak",
               "name" => "travel cloak",
               "quantity" => 1
             },
             %{
               "copper_value" => 8,
               "id" => "waterskin",
               "name" => "waterskin",
               "quantity" => 1
             },
             %{
               "copper_value" => 12,
               "id" => "trail_rations",
               "name" => "trail rations (3 days)",
               "quantity" => 1
             },
             %{
               "copper_value" => 8,
               "id" => "flint_and_steel",
               "name" => "flint and steel",
               "quantity" => 1
             },
             %{
               "copper_value" => 20,
               "id" => "bedroll",
               "name" => "bedroll",
               "quantity" => 1
             },
             %{
               "copper_value" => 60,
               "id" => "short_sword",
               "name" => "Short sword",
               "quantity" => 1
             }
           ],
           "learning_failures" => %{},
           "learning_points" => %{},
           "maslow" => "safety",
           "name" => "Brokk",
           "ocean" => %{
             "agreeableness" => 3,
             "conscientiousness" => 9,
             "extraversion" => 5,
             "neuroticism" => 3,
             "openness" => 4
           },
           "race" => "dwarf",
           "skills" => %{
             "deception" => 5,
             "etiquette" => 3,
             "intimidation" => 5,
             "melee_combat" => 7,
             "ranged_combat" => 5,
             "survival" => 5,
             "tactics" => 5
           },
           "stats" => %{
             "CHA" => 14,
             "CON" => 17,
             "DEX" => 11,
             "INT" => 12,
             "STR" => 13,
             "WIS" => 11
           },
           "vitality" => "ok",
           "wound_max" => 6,
           "wounds" => 0
         }},
      draft: %TalesForge.Characters.Creation.Draft{
        adventure_id: "tin_valley",
        seed_key: "g-roll",
        name: "Brokk",
        race: "dwarf",
        class: "warrior",
        occupation: "soldier",
        model: "stat_roll",
        base_stats: %{
          "CHA" => 15,
          "CON" => 15,
          "DEX" => 11,
          "INT" => 12,
          "STR" => 12,
          "WIS" => 11
        },
        rolled_stats: %{
          "CHA" => 15,
          "CON" => 15,
          "DEX" => 11,
          "INT" => 12,
          "STR" => 12,
          "WIS" => 11
        },
        rerolls_left: 1,
        text_labels: nil,
        approved: false,
        race_picks: [],
        skills: %{
          "deception" => 5,
          "etiquette" => 3,
          "intimidation" => 5,
          "ranged_combat" => 5,
          "survival" => 5,
          "tactics" => 5
        },
        edited: MapSet.new([:stats]),
        conversation: nil,
        adjustments: %TalesForge.Characters.Creation.Adjustments.Net{
          stats: %{},
          ocean: %{}
        },
        parts: %{},
        declined: %{},
        reasked: nil,
        cleared: [],
        filled_at: nil
      },
      final_stats: %{
        "CHA" => 14,
        "CON" => 17,
        "DEX" => 11,
        "INT" => 12,
        "STR" => 13,
        "WIS" => 11
      },
      race_modifiers: %{"CHA" => -1, "CON" => 2, "STR" => 1},
      points_left: -1,
      free_skills: %{
        "intimidation" => 1,
        "melee_combat" => 7,
        "ranged_combat" => 1,
        "survival" => 3,
        "tactics" => 4
      },
      skill_levels: %{
        "deception" => 5,
        "etiquette" => 3,
        "intimidation" => 5,
        "melee_combat" => 7,
        "ranged_combat" => 5,
        "survival" => 5,
        "tactics" => 5
      },
      skill_budget: 28,
      skill_points_spent: 28,
      signature_skills: ["melee_combat"],
      suggested: %{
        "deception" => 5,
        "etiquette" => 3,
        "intimidation" => 5,
        "ranged_combat" => 5,
        "survival" => 5,
        "tactics" => 5
      }
    },
    "elf ranger hunter" => %{
      validate: {:error, [stats: "75 points at most; 77 spent"]},
      finalize: {:error, [stats: "75 points at most; 77 spent"]},
      draft: %TalesForge.Characters.Creation.Draft{
        adventure_id: "tin_valley",
        seed_key: "g-elf",
        name: "Mira Vale",
        race: "elf",
        class: "ranger",
        occupation: "hunter",
        model: "point_buy",
        base_stats: %{
          "CHA" => 12,
          "CON" => 12,
          "DEX" => 16,
          "INT" => 12,
          "STR" => 12,
          "WIS" => 13
        },
        rolled_stats: nil,
        rerolls_left: 0,
        text_labels: nil,
        approved: false,
        race_picks: ["WIS"],
        skills: %{
          "arcana" => 1,
          "dodge" => 5,
          "insight" => 3,
          "lockpicking" => 5,
          "stealth" => 4,
          "survival" => 5,
          "tracking" => 5
        },
        edited: MapSet.new([:stats, :skills, :occupation]),
        conversation: nil,
        adjustments: %TalesForge.Characters.Creation.Adjustments.Net{
          stats: %{},
          ocean: %{}
        },
        parts: %{},
        declined: %{},
        reasked: nil,
        cleared: [],
        filled_at: nil
      },
      final_stats: %{
        "CHA" => 12,
        "CON" => 11,
        "DEX" => 18,
        "INT" => 12,
        "STR" => 12,
        "WIS" => 14
      },
      race_modifiers: %{"CON" => -1, "DEX" => 2, "WIS" => 1},
      points_left: -2,
      free_skills: %{
        "ranged_combat" => 7,
        "stealth" => 1,
        "survival" => 4,
        "tracking" => 4
      },
      skill_levels: %{
        "arcana" => 1,
        "dodge" => 5,
        "insight" => 3,
        "lockpicking" => 5,
        "ranged_combat" => 7,
        "stealth" => 4,
        "survival" => 5,
        "tracking" => 5
      },
      skill_budget: 28,
      skill_points_spent: 26,
      signature_skills: ["ranged_combat"],
      suggested: %{
        "arcana" => 1,
        "dodge" => 5,
        "insight" => 3,
        "lockpicking" => 5,
        "stealth" => 5,
        "survival" => 5,
        "tracking" => 5
      }
    },
    "half-elf picks" => %{
      validate: :ok,
      finalize:
        {:ok,
         %{
           "class" => "scholar",
           "coins" => %{"copper" => 0, "gold" => 1, "silver" => 0},
           "concerns" => [
             %{
               "focus" => "knowledge",
               "priority" => 5,
               "text" => "Find the missing piece of the research"
             }
           ],
           "creation" => %{
             "base_stats" => %{
               "CHA" => 12,
               "CON" => 12,
               "DEX" => 12,
               "INT" => 14,
               "STR" => 12,
               "WIS" => 13
             },
             "derive" => %{
               "occupation" => "scholar",
               "seniority" => "apprentice",
               "standing" => "commoner"
             },
             "model" => "point_buy",
             "occupation" => "scholar",
             "points_spent" => 75,
             "race_picks" => [],
             "seed_key" => "g-half",
             "skill_choices" => %{
               "deception" => 5,
               "dodge" => 5,
               "history" => 5,
               "insight" => 5,
               "tactics" => 5
             },
             "skill_points_spent" => 28
           },
           "id" => "pc_ilse",
           "inventory" => [
             %{
               "copper_value" => 30,
               "id" => "travel_cloak",
               "name" => "travel cloak",
               "quantity" => 1
             },
             %{
               "copper_value" => 8,
               "id" => "waterskin",
               "name" => "waterskin",
               "quantity" => 1
             },
             %{
               "copper_value" => 12,
               "id" => "trail_rations",
               "name" => "trail rations (3 days)",
               "quantity" => 1
             },
             %{
               "copper_value" => 8,
               "id" => "flint_and_steel",
               "name" => "flint and steel",
               "quantity" => 1
             },
             %{
               "copper_value" => 20,
               "id" => "bedroll",
               "name" => "bedroll",
               "quantity" => 1
             },
             %{
               "copper_value" => 30,
               "id" => "writing_kit",
               "name" => "writing kit",
               "quantity" => 1
             },
             %{
               "copper_value" => 25,
               "id" => "lantern",
               "name" => "Lantern",
               "quantity" => 1
             }
           ],
           "learning_failures" => %{},
           "learning_points" => %{},
           "maslow" => "esteem",
           "name" => "Ilse",
           "ocean" => %{
             "agreeableness" => 6,
             "conscientiousness" => 5,
             "extraversion" => 5,
             "neuroticism" => 6,
             "openness" => 8
           },
           "race" => "half_elf",
           "skills" => %{
             "arcana" => 5,
             "deception" => 5,
             "dodge" => 5,
             "history" => 5,
             "insight" => 5,
             "tactics" => 5
           },
           "stats" => %{
             "CHA" => 13,
             "CON" => 12,
             "DEX" => 13,
             "INT" => 14,
             "STR" => 12,
             "WIS" => 13
           },
           "vitality" => "ok",
           "wound_max" => 4,
           "wounds" => 0
         }},
      draft: %TalesForge.Characters.Creation.Draft{
        adventure_id: "tin_valley",
        seed_key: "g-half",
        name: "Ilse",
        race: "half_elf",
        class: "scholar",
        occupation: "scholar",
        model: "point_buy",
        base_stats: %{
          "CHA" => 12,
          "CON" => 12,
          "DEX" => 12,
          "INT" => 14,
          "STR" => 12,
          "WIS" => 13
        },
        rolled_stats: nil,
        rerolls_left: 0,
        text_labels: nil,
        approved: false,
        race_picks: [],
        skills: %{
          "deception" => 5,
          "dodge" => 5,
          "history" => 5,
          "insight" => 5,
          "tactics" => 5
        },
        edited: MapSet.new([]),
        conversation: nil,
        adjustments: %TalesForge.Characters.Creation.Adjustments.Net{
          stats: %{},
          ocean: %{}
        },
        parts: %{},
        declined: %{},
        reasked: nil,
        cleared: [],
        filled_at: nil
      },
      final_stats: %{
        "CHA" => 13,
        "CON" => 12,
        "DEX" => 13,
        "INT" => 14,
        "STR" => 12,
        "WIS" => 13
      },
      race_modifiers: %{"CHA" => 1, "DEX" => 1},
      points_left: 0,
      free_skills: %{"arcana" => 5, "history" => 4, "insight" => 2},
      skill_levels: %{
        "arcana" => 5,
        "deception" => 5,
        "dodge" => 5,
        "history" => 5,
        "insight" => 5,
        "tactics" => 5
      },
      skill_budget: 28,
      skill_points_spent: 28,
      signature_skills: [],
      suggested: %{
        "deception" => 5,
        "dodge" => 5,
        "history" => 5,
        "insight" => 5,
        "tactics" => 5
      }
    },
    "many errors" => %{
      validate:
        {:error,
         [
           name: "type a name",
           stats: "75 points at most; 108 spent",
           stats: "CHA would be 19 after the half_elf modifier (+1); it must be 3–18",
           stats: "DEX would be 19 after the half_elf modifier (+1); it must be 3–18",
           skills: "28 skill points at most; 46 spent",
           skills: "a skill goes up to 7 at most",
           skills: "choose at least 5 skills; 4 so far"
         ]},
      finalize:
        {:error,
         [
           name: "type a name",
           stats: "75 points at most; 108 spent",
           stats: "CHA would be 19 after the half_elf modifier (+1); it must be 3–18",
           stats: "DEX would be 19 after the half_elf modifier (+1); it must be 3–18",
           skills: "28 skill points at most; 46 spent",
           skills: "a skill goes up to 7 at most",
           skills: "choose at least 5 skills; 4 so far"
         ]},
      draft: %TalesForge.Characters.Creation.Draft{
        adventure_id: "tin_valley",
        seed_key: "g-bad",
        name: "",
        race: "half_elf",
        class: "none",
        occupation: "laborer",
        model: "point_buy",
        base_stats: %{
          "CHA" => 18,
          "CON" => 18,
          "DEX" => 18,
          "INT" => 18,
          "STR" => 18,
          "WIS" => 18
        },
        rolled_stats: nil,
        rerolls_left: 0,
        text_labels: nil,
        approved: false,
        race_picks: ["STR"],
        skills: %{"stealth" => 18},
        edited: MapSet.new([]),
        conversation: nil,
        adjustments: %TalesForge.Characters.Creation.Adjustments.Net{
          stats: %{},
          ocean: %{}
        },
        parts: %{},
        declined: %{},
        reasked: nil,
        cleared: [],
        filled_at: nil
      },
      final_stats: %{
        "CHA" => 19,
        "CON" => 18,
        "DEX" => 19,
        "INT" => 18,
        "STR" => 18,
        "WIS" => 18
      },
      race_modifiers: %{"CHA" => 1, "DEX" => 1},
      points_left: -33,
      free_skills: %{"climbing" => 2, "survival" => 1, "unarmed_combat" => 2},
      skill_levels: %{
        "climbing" => 2,
        "stealth" => 18,
        "survival" => 1,
        "unarmed_combat" => 2
      },
      skill_budget: 28,
      skill_points_spent: 46,
      signature_skills: ["stealth"],
      suggested: %{
        "climbing" => 5,
        "deception" => 4,
        "dodge" => 4,
        "etiquette" => 4,
        "intimidation" => 1,
        "survival" => 4,
        "unarmed_combat" => 4
      }
    },
    "named human" => %{
      validate: :ok,
      finalize:
        {:ok,
         %{
           "class" => "none",
           "coins" => %{"copper" => 0, "gold" => 1, "silver" => 0},
           "concerns" => [
             %{
               "focus" => "wages",
               "priority" => 5,
               "text" => "Get paid for the week's work"
             }
           ],
           "creation" => %{
             "base_stats" => %{
               "CHA" => 12,
               "CON" => 12,
               "DEX" => 12,
               "INT" => 12,
               "STR" => 12,
               "WIS" => 12
             },
             "derive" => %{
               "occupation" => "laborer",
               "seniority" => "apprentice",
               "standing" => "commoner"
             },
             "model" => "point_buy",
             "occupation" => "laborer",
             "points_spent" => 72,
             "race_picks" => ["STR", "DEX"],
             "seed_key" => "g-human",
             "skill_choices" => %{
               "climbing" => 5,
               "dodge" => 4,
               "lockpicking" => 4,
               "melee_combat" => 4,
               "ranged_combat" => 1,
               "survival" => 5,
               "unarmed_combat" => 4
             },
             "skill_points_spent" => 30
           },
           "id" => "pc_ada_lovelace",
           "inventory" => [
             %{
               "copper_value" => 30,
               "id" => "travel_cloak",
               "name" => "travel cloak",
               "quantity" => 1
             },
             %{
               "copper_value" => 8,
               "id" => "waterskin",
               "name" => "waterskin",
               "quantity" => 1
             },
             %{
               "copper_value" => 12,
               "id" => "trail_rations",
               "name" => "trail rations (3 days)",
               "quantity" => 1
             },
             %{
               "copper_value" => 8,
               "id" => "flint_and_steel",
               "name" => "flint and steel",
               "quantity" => 1
             },
             %{
               "copper_value" => 20,
               "id" => "bedroll",
               "name" => "bedroll",
               "quantity" => 1
             },
             %{
               "copper_value" => 8,
               "id" => "rope_coil",
               "name" => "Coil of rope",
               "quantity" => 1
             },
             %{
               "copper_value" => 3,
               "id" => "lamp_oil",
               "name" => "Flask of lamp oil",
               "quantity" => 1
             },
             %{
               "copper_value" => 25,
               "id" => "lantern",
               "name" => "Lantern",
               "quantity" => 1
             },
             %{
               "copper_value" => 20,
               "id" => "miners_pick",
               "name" => "miner's pick",
               "quantity" => 1
             }
           ],
           "learning_failures" => %{},
           "learning_points" => %{},
           "maslow" => "safety",
           "name" => "Ada Lovelace",
           "ocean" => %{
             "agreeableness" => 5,
             "conscientiousness" => 4,
             "extraversion" => 6,
             "neuroticism" => 6,
             "openness" => 4
           },
           "race" => "human",
           "skills" => %{
             "climbing" => 5,
             "dodge" => 4,
             "lockpicking" => 4,
             "melee_combat" => 4,
             "ranged_combat" => 1,
             "survival" => 5,
             "unarmed_combat" => 4
           },
           "stats" => %{
             "CHA" => 12,
             "CON" => 12,
             "DEX" => 13,
             "INT" => 12,
             "STR" => 13,
             "WIS" => 12
           },
           "vitality" => "ok",
           "wound_max" => 4,
           "wounds" => 0
         }},
      draft: %TalesForge.Characters.Creation.Draft{
        adventure_id: "tin_valley",
        seed_key: "g-human",
        name: "Ada Lovelace",
        race: "human",
        class: "none",
        occupation: "laborer",
        model: "point_buy",
        base_stats: %{
          "CHA" => 12,
          "CON" => 12,
          "DEX" => 12,
          "INT" => 12,
          "STR" => 12,
          "WIS" => 12
        },
        rolled_stats: nil,
        rerolls_left: 0,
        text_labels: nil,
        approved: false,
        race_picks: ["STR", "DEX"],
        skills: %{
          "climbing" => 5,
          "dodge" => 4,
          "lockpicking" => 4,
          "melee_combat" => 4,
          "ranged_combat" => 1,
          "survival" => 5,
          "unarmed_combat" => 4
        },
        edited: MapSet.new([]),
        conversation: nil,
        adjustments: %TalesForge.Characters.Creation.Adjustments.Net{
          stats: %{},
          ocean: %{}
        },
        parts: %{},
        declined: %{},
        reasked: nil,
        cleared: [],
        filled_at: nil
      },
      final_stats: %{
        "CHA" => 12,
        "CON" => 12,
        "DEX" => 13,
        "INT" => 12,
        "STR" => 13,
        "WIS" => 12
      },
      race_modifiers: %{"DEX" => 1, "STR" => 1},
      points_left: 3,
      free_skills: %{"climbing" => 2, "survival" => 1, "unarmed_combat" => 2},
      skill_levels: %{
        "climbing" => 5,
        "dodge" => 4,
        "lockpicking" => 4,
        "melee_combat" => 4,
        "ranged_combat" => 1,
        "survival" => 5,
        "unarmed_combat" => 4
      },
      skill_budget: 30,
      skill_points_spent: 30,
      signature_skills: [],
      suggested: %{
        "climbing" => 5,
        "dodge" => 4,
        "lockpicking" => 4,
        "melee_combat" => 4,
        "ranged_combat" => 1,
        "survival" => 5,
        "unarmed_combat" => 4
      }
    },
    "rolled then edited" => %{
      validate: {:error, [stats: "the stats must be the rolled stats"]},
      finalize: {:error, [stats: "the stats must be the rolled stats"]},
      draft: %TalesForge.Characters.Creation.Draft{
        adventure_id: "tin_valley",
        seed_key: "g-roll",
        name: "Brokk",
        race: "dwarf",
        class: "warrior",
        occupation: "soldier",
        model: "stat_roll",
        base_stats: %{
          "CHA" => 15,
          "CON" => 15,
          "DEX" => 11,
          "INT" => 12,
          "STR" => 3,
          "WIS" => 11
        },
        rolled_stats: %{
          "CHA" => 15,
          "CON" => 15,
          "DEX" => 11,
          "INT" => 12,
          "STR" => 12,
          "WIS" => 11
        },
        rerolls_left: 0,
        text_labels: nil,
        approved: false,
        race_picks: [],
        skills: %{
          "deception" => 5,
          "etiquette" => 3,
          "intimidation" => 5,
          "ranged_combat" => 5,
          "survival" => 5,
          "tactics" => 5
        },
        edited: MapSet.new([:stats]),
        conversation: nil,
        adjustments: %TalesForge.Characters.Creation.Adjustments.Net{
          stats: %{},
          ocean: %{}
        },
        parts: %{},
        declined: %{},
        reasked: nil,
        cleared: [],
        filled_at: nil
      },
      final_stats: %{
        "CHA" => 14,
        "CON" => 17,
        "DEX" => 11,
        "INT" => 12,
        "STR" => 4,
        "WIS" => 11
      },
      race_modifiers: %{"CHA" => -1, "CON" => 2, "STR" => 1},
      points_left: 8,
      free_skills: %{
        "intimidation" => 1,
        "melee_combat" => 7,
        "ranged_combat" => 1,
        "survival" => 3,
        "tactics" => 4
      },
      skill_levels: %{
        "deception" => 5,
        "etiquette" => 3,
        "intimidation" => 5,
        "melee_combat" => 7,
        "ranged_combat" => 5,
        "survival" => 5,
        "tactics" => 5
      },
      skill_budget: 28,
      skill_points_spent: 28,
      signature_skills: ["melee_combat"],
      suggested: %{
        "deception" => 5,
        "etiquette" => 3,
        "intimidation" => 5,
        "ranged_combat" => 5,
        "survival" => 5,
        "tactics" => 5
      }
    },
    "skills over the caps" => %{
      validate:
        {:error,
         [
           skills: "30 skill points at most; 85 spent",
           skills: "2 signature skills at most (above 5); 4 chosen",
           skills: "a skill goes up to 7 at most"
         ]},
      finalize:
        {:error,
         [
           skills: "30 skill points at most; 85 spent",
           skills: "2 signature skills at most (above 5); 4 chosen",
           skills: "a skill goes up to 7 at most"
         ]},
      draft: %TalesForge.Characters.Creation.Draft{
        adventure_id: "tin_valley",
        seed_key: "g-caps",
        name: "Cap",
        race: "human",
        class: "none",
        occupation: "laborer",
        model: "point_buy",
        base_stats: %{
          "CHA" => 12,
          "CON" => 12,
          "DEX" => 12,
          "INT" => 12,
          "STR" => 12,
          "WIS" => 12
        },
        rolled_stats: nil,
        rerolls_left: 0,
        text_labels: nil,
        approved: false,
        race_picks: ["STR", "DEX"],
        skills: %{
          "arcana" => 9,
          "history" => 12,
          "lockpicking" => 9,
          "stealth" => 9
        },
        edited: MapSet.new([]),
        conversation: nil,
        adjustments: %TalesForge.Characters.Creation.Adjustments.Net{
          stats: %{},
          ocean: %{}
        },
        parts: %{},
        declined: %{},
        reasked: nil,
        cleared: [],
        filled_at: nil
      },
      final_stats: %{
        "CHA" => 12,
        "CON" => 12,
        "DEX" => 13,
        "INT" => 12,
        "STR" => 13,
        "WIS" => 12
      },
      race_modifiers: %{"DEX" => 1, "STR" => 1},
      points_left: 3,
      free_skills: %{"climbing" => 2, "survival" => 1, "unarmed_combat" => 2},
      skill_levels: %{
        "arcana" => 9,
        "climbing" => 2,
        "history" => 12,
        "lockpicking" => 9,
        "stealth" => 9,
        "survival" => 1,
        "unarmed_combat" => 2
      },
      skill_budget: 30,
      skill_points_spent: 85,
      signature_skills: ["arcana", "history", "lockpicking", "stealth"],
      suggested: %{
        "climbing" => 5,
        "dodge" => 4,
        "lockpicking" => 4,
        "melee_combat" => 4,
        "ranged_combat" => 1,
        "survival" => 5,
        "unarmed_combat" => 4
      }
    }
  },
  race_picks: %{
    {"dwarf", []} => {:error, {:race_picks, "dwarf has no stat choice"}},
    {"dwarf", ["INT"]} => {:error, {:race_picks, "dwarf has no stat choice"}},
    {"dwarf", ["LUCK"]} => {:error, {:race_picks, "dwarf has no stat choice"}},
    {"dwarf", ["STR"]} => {:error, {:race_picks, "dwarf has no stat choice"}},
    {"dwarf", ["STR", "DEX"]} => {:error, {:race_picks, "dwarf has no stat choice"}},
    {"dwarf", ["STR", "STR"]} => {:error, {:race_picks, "dwarf has no stat choice"}},
    {"dwarf", ["WIS"]} => {:error, {:race_picks, "dwarf has no stat choice"}},
    {"elf", []} => {:error, {:race_picks, "choose 1 different stats for the elf bonus"}},
    {"elf", ["INT"]} =>
      {:ok,
       %TalesForge.Characters.Creation.Draft{
         adventure_id: "tin_valley",
         seed_key: "g-picks",
         name: "",
         race: "elf",
         class: "none",
         occupation: "laborer",
         model: "point_buy",
         base_stats: %{
           "CHA" => 12,
           "CON" => 12,
           "DEX" => 12,
           "INT" => 12,
           "STR" => 12,
           "WIS" => 12
         },
         rolled_stats: nil,
         rerolls_left: 0,
         text_labels: nil,
         approved: false,
         race_picks: ["INT"],
         skills: %{
           "climbing" => 4,
           "dodge" => 4,
           "lockpicking" => 4,
           "ranged_combat" => 5,
           "stealth" => 1,
           "survival" => 5,
           "unarmed_combat" => 4
         },
         edited: MapSet.new([:race_picks]),
         conversation: nil,
         adjustments: %TalesForge.Characters.Creation.Adjustments.Net{
           stats: %{},
           ocean: %{}
         },
         parts: %{},
         declined: %{},
         reasked: nil,
         cleared: [],
         filled_at: nil
       }},
    {"elf", ["LUCK"]} => {:error, {:race_picks, "the elf bonus goes to INT or WIS"}},
    {"elf", ["STR"]} => {:error, {:race_picks, "the elf bonus goes to INT or WIS"}},
    {"elf", ["STR", "DEX"]} =>
      {:error, {:race_picks, "choose 1 different stats for the elf bonus"}},
    {"elf", ["STR", "STR"]} =>
      {:error, {:race_picks, "choose 1 different stats for the elf bonus"}},
    {"elf", ["WIS"]} =>
      {:ok,
       %TalesForge.Characters.Creation.Draft{
         adventure_id: "tin_valley",
         seed_key: "g-picks",
         name: "",
         race: "elf",
         class: "none",
         occupation: "laborer",
         model: "point_buy",
         base_stats: %{
           "CHA" => 12,
           "CON" => 12,
           "DEX" => 12,
           "INT" => 12,
           "STR" => 12,
           "WIS" => 12
         },
         rolled_stats: nil,
         rerolls_left: 0,
         text_labels: nil,
         approved: false,
         race_picks: ["WIS"],
         skills: %{
           "climbing" => 4,
           "dodge" => 4,
           "lockpicking" => 4,
           "ranged_combat" => 5,
           "stealth" => 1,
           "survival" => 5,
           "unarmed_combat" => 4
         },
         edited: MapSet.new([:race_picks]),
         conversation: nil,
         adjustments: %TalesForge.Characters.Creation.Adjustments.Net{
           stats: %{},
           ocean: %{}
         },
         parts: %{},
         declined: %{},
         reasked: nil,
         cleared: [],
         filled_at: nil
       }},
    {"half_elf", []} => {:error, {:race_picks, "half_elf has no stat choice"}},
    {"half_elf", ["INT"]} => {:error, {:race_picks, "half_elf has no stat choice"}},
    {"half_elf", ["LUCK"]} => {:error, {:race_picks, "half_elf has no stat choice"}},
    {"half_elf", ["STR"]} => {:error, {:race_picks, "half_elf has no stat choice"}},
    {"half_elf", ["STR", "DEX"]} => {:error, {:race_picks, "half_elf has no stat choice"}},
    {"half_elf", ["STR", "STR"]} => {:error, {:race_picks, "half_elf has no stat choice"}},
    {"half_elf", ["WIS"]} => {:error, {:race_picks, "half_elf has no stat choice"}},
    {"human", []} => {:error, {:race_picks, "choose 2 different stats for the human bonus"}},
    {"human", ["INT"]} => {:error, {:race_picks, "choose 2 different stats for the human bonus"}},
    {"human", ["LUCK"]} =>
      {:error, {:race_picks, "choose 2 different stats for the human bonus"}},
    {"human", ["STR"]} => {:error, {:race_picks, "choose 2 different stats for the human bonus"}},
    {"human", ["STR", "DEX"]} =>
      {:ok,
       %TalesForge.Characters.Creation.Draft{
         adventure_id: "tin_valley",
         seed_key: "g-picks",
         name: "",
         race: "human",
         class: "none",
         occupation: "laborer",
         model: "point_buy",
         base_stats: %{
           "CHA" => 12,
           "CON" => 12,
           "DEX" => 12,
           "INT" => 12,
           "STR" => 12,
           "WIS" => 12
         },
         rolled_stats: nil,
         rerolls_left: 0,
         text_labels: nil,
         approved: false,
         race_picks: ["STR", "DEX"],
         skills: %{
           "climbing" => 5,
           "dodge" => 4,
           "lockpicking" => 4,
           "melee_combat" => 4,
           "ranged_combat" => 1,
           "survival" => 5,
           "unarmed_combat" => 4
         },
         edited: MapSet.new([:race_picks]),
         conversation: nil,
         adjustments: %TalesForge.Characters.Creation.Adjustments.Net{
           stats: %{},
           ocean: %{}
         },
         parts: %{},
         declined: %{},
         reasked: nil,
         cleared: [],
         filled_at: nil
       }},
    {"human", ["STR", "STR"]} =>
      {:error, {:race_picks, "choose 2 different stats for the human bonus"}},
    {"human", ["WIS"]} => {:error, {:race_picks, "choose 2 different stats for the human bonus"}}
  }
}
