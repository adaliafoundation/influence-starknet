use influence::types::{InventoryItem, InventoryItemTrait};

const RECIPE_VERSION: u64 = 1;

#[derive(Copy, Drop)]
struct Recipe {
    host: u64,
    kind: u64,
    max: u64,
    time: u64,
    inputs: Span<InventoryItem>
}

fn recipe(module_type: u64, version: u64) -> Recipe {
    assert(version == RECIPE_VERSION, 'unknown module recipe');
    if module_type == 101 {
        return Recipe {
            host: 1,
            kind: 1,
            max: 2,
            time: 864000,
            inputs: array![
                InventoryItemTrait::new(44, 200000),
                InventoryItemTrait::new(69, 175000),
                InventoryItemTrait::new(70, 100000)
            ]
                .span()
        };
    }
    if module_type == 202 {
        return Recipe {
            host: 2,
            kind: 2,
            max: 2,
            time: 725760,
            inputs: array![
                InventoryItemTrait::new(44, 87500),
                InventoryItemTrait::new(69, 105000),
                InventoryItemTrait::new(125, 1050),
                InventoryItemTrait::new(243, 2)
            ]
                .span()
        };
    }
    if module_type == 203 {
        return Recipe {
            host: 2,
            kind: 3,
            max: 2,
            time: 1244160,
            inputs: array![
                InventoryItemTrait::new(44, 300000),
                InventoryItemTrait::new(69, 220000),
                InventoryItemTrait::new(70, 60000),
                InventoryItemTrait::new(97, 10000),
                InventoryItemTrait::new(132, 2000),
                InventoryItemTrait::new(145, 16),
                InventoryItemTrait::new(169, 2000),
                InventoryItemTrait::new(206, 80),
                InventoryItemTrait::new(209, 24),
                InventoryItemTrait::new(213, 20),
                InventoryItemTrait::new(215, 12),
                InventoryItemTrait::new(243, 8)
            ]
                .span()
        };
    }
    if module_type == 302 {
        return Recipe {
            host: 3,
            kind: 2,
            max: 2,
            time: 1658880,
            inputs: array![
                InventoryItemTrait::new(44, 240000),
                InventoryItemTrait::new(69, 120000),
                InventoryItemTrait::new(70, 80000),
                InventoryItemTrait::new(104, 1),
                InventoryItemTrait::new(237, 5),
                InventoryItemTrait::new(238, 1),
                InventoryItemTrait::new(240, 1),
                InventoryItemTrait::new(243, 6),
                InventoryItemTrait::new(244, 2)
            ]
                .span()
        };
    }
    if module_type == 303 {
        return Recipe {
            host: 3,
            kind: 3,
            max: 2,
            time: 2488320,
            inputs: array![
                InventoryItemTrait::new(44, 800000),
                InventoryItemTrait::new(69, 320000),
                InventoryItemTrait::new(97, 20000),
                InventoryItemTrait::new(121, 2500),
                InventoryItemTrait::new(133, 12),
                InventoryItemTrait::new(145, 24),
                InventoryItemTrait::new(149, 16),
                InventoryItemTrait::new(172, 80000),
                InventoryItemTrait::new(209, 160),
                InventoryItemTrait::new(213, 50),
                InventoryItemTrait::new(221, 48),
                InventoryItemTrait::new(243, 20)
            ]
                .span()
        };
    }
    if module_type == 306 {
        return Recipe {
            host: 3,
            kind: 6,
            max: 1,
            time: 622080,
            inputs: array![
                InventoryItemTrait::new(68, 800),
                InventoryItemTrait::new(97, 4000),
                InventoryItemTrait::new(121, 2000),
                InventoryItemTrait::new(149, 3),
                InventoryItemTrait::new(172, 12000),
                InventoryItemTrait::new(209, 80),
                InventoryItemTrait::new(213, 11),
                InventoryItemTrait::new(221, 16)
            ]
                .span()
        };
    }
    if module_type == 402 {
        return Recipe {
            host: 4,
            kind: 2,
            max: 2,
            time: 1382400,
            inputs: array![
                InventoryItemTrait::new(24, 560000),
                InventoryItemTrait::new(41, 120000),
                InventoryItemTrait::new(44, 200000),
                InventoryItemTrait::new(56, 120000),
                InventoryItemTrait::new(69, 40000),
                InventoryItemTrait::new(70, 120000),
                InventoryItemTrait::new(74, 10000),
                InventoryItemTrait::new(180, 50000),
                InventoryItemTrait::new(237, 6),
                InventoryItemTrait::new(238, 5),
                InventoryItemTrait::new(240, 1),
                InventoryItemTrait::new(243, 3)
            ]
                .span()
        };
    }
    if module_type == 403 {
        return Recipe {
            host: 4,
            kind: 3,
            max: 2,
            time: 2073600,
            inputs: array![
                InventoryItemTrait::new(24, 1680000),
                InventoryItemTrait::new(41, 300000),
                InventoryItemTrait::new(44, 600000),
                InventoryItemTrait::new(56, 360000),
                InventoryItemTrait::new(70, 540000),
                InventoryItemTrait::new(131, 12000),
                InventoryItemTrait::new(149, 16),
                InventoryItemTrait::new(172, 30000),
                InventoryItemTrait::new(180, 150000),
                InventoryItemTrait::new(209, 120),
                InventoryItemTrait::new(221, 48),
                InventoryItemTrait::new(243, 12)
            ]
                .span()
        };
    }
    if module_type == 406 {
        return Recipe {
            host: 4,
            kind: 6,
            max: 1,
            time: 518400,
            inputs: array![
                InventoryItemTrait::new(24, 6000),
                InventoryItemTrait::new(42, 2000),
                InventoryItemTrait::new(121, 1000),
                InventoryItemTrait::new(131, 2000),
                InventoryItemTrait::new(172, 8000),
                InventoryItemTrait::new(209, 60),
                InventoryItemTrait::new(213, 20),
                InventoryItemTrait::new(221, 24)
            ]
                .span()
        };
    }
    if module_type == 502 {
        return Recipe {
            host: 5,
            kind: 2,
            max: 2,
            time: 2592000,
            inputs: array![
                InventoryItemTrait::new(44, 450000),
                InventoryItemTrait::new(69, 550000),
                InventoryItemTrait::new(70, 350000),
                InventoryItemTrait::new(237, 2),
                InventoryItemTrait::new(238, 20),
                InventoryItemTrait::new(240, 4),
                InventoryItemTrait::new(243, 10),
                InventoryItemTrait::new(244, 3)
            ]
                .span()
        };
    }
    if module_type == 503 {
        return Recipe {
            host: 5,
            kind: 3,
            max: 2,
            time: 3110400,
            inputs: array![
                InventoryItemTrait::new(44, 1080000),
                InventoryItemTrait::new(68, 2000),
                InventoryItemTrait::new(69, 1100000),
                InventoryItemTrait::new(70, 700000),
                InventoryItemTrait::new(97, 15000),
                InventoryItemTrait::new(145, 80),
                InventoryItemTrait::new(173, 100),
                InventoryItemTrait::new(186, 200),
                InventoryItemTrait::new(206, 400),
                InventoryItemTrait::new(213, 100),
                InventoryItemTrait::new(215, 120),
                InventoryItemTrait::new(243, 24)
            ]
                .span()
        };
    }
    if module_type == 506 {
        return Recipe {
            host: 5,
            kind: 6,
            max: 1,
            time: 777600,
            inputs: array![
                InventoryItemTrait::new(68, 500),
                InventoryItemTrait::new(122, 8000),
                InventoryItemTrait::new(132, 1500),
                InventoryItemTrait::new(145, 12),
                InventoryItemTrait::new(173, 8),
                InventoryItemTrait::new(186, 20),
                InventoryItemTrait::new(206, 80),
                InventoryItemTrait::new(213, 12),
                InventoryItemTrait::new(215, 12)
            ]
                .span()
        };
    }
    if module_type == 602 {
        return Recipe {
            host: 6,
            kind: 2,
            max: 2,
            time: 4665600,
            inputs: array![
                InventoryItemTrait::new(44, 750000),
                InventoryItemTrait::new(69, 1000000),
                InventoryItemTrait::new(70, 500000),
                InventoryItemTrait::new(237, 4),
                InventoryItemTrait::new(238, 30),
                InventoryItemTrait::new(240, 5),
                InventoryItemTrait::new(243, 12),
                InventoryItemTrait::new(244, 3)
            ]
                .span()
        };
    }
    if module_type == 604 {
        return Recipe {
            host: 6,
            kind: 4,
            max: 2,
            time: 5598720,
            inputs: array![
                InventoryItemTrait::new(44, 1800000),
                InventoryItemTrait::new(69, 2050000),
                InventoryItemTrait::new(70, 1000000),
                InventoryItemTrait::new(133, 12),
                InventoryItemTrait::new(145, 100),
                InventoryItemTrait::new(173, 160),
                InventoryItemTrait::new(186, 400),
                InventoryItemTrait::new(206, 600),
                InventoryItemTrait::new(213, 160),
                InventoryItemTrait::new(215, 180),
                InventoryItemTrait::new(243, 30),
                InventoryItemTrait::new(244, 8)
            ]
                .span()
        };
    }
    if module_type == 605 {
        return Recipe {
            host: 6,
            kind: 5,
            max: 2,
            time: 5598720,
            inputs: array![
                InventoryItemTrait::new(44, 1800000),
                InventoryItemTrait::new(68, 4000),
                InventoryItemTrait::new(69, 2180000),
                InventoryItemTrait::new(70, 1000000),
                InventoryItemTrait::new(101, 200000),
                InventoryItemTrait::new(133, 24),
                InventoryItemTrait::new(145, 120),
                InventoryItemTrait::new(147, 60),
                InventoryItemTrait::new(173, 80),
                InventoryItemTrait::new(210, 12),
                InventoryItemTrait::new(243, 24),
                InventoryItemTrait::new(244, 12)
            ]
                .span()
        };
    }
    if module_type == 606 {
        return Recipe {
            host: 6,
            kind: 6,
            max: 1,
            time: 2332800,
            inputs: array![
                InventoryItemTrait::new(68, 1000),
                InventoryItemTrait::new(101, 8000),
                InventoryItemTrait::new(133, 4),
                InventoryItemTrait::new(145, 24),
                InventoryItemTrait::new(173, 58),
                InventoryItemTrait::new(186, 40),
                InventoryItemTrait::new(206, 120),
                InventoryItemTrait::new(213, 60),
                InventoryItemTrait::new(215, 24)
            ]
                .span()
        };
    }
    if module_type == 701 {
        return Recipe {
            host: 7,
            kind: 1,
            max: 5,
            time: 1866240,
            inputs: array![
                InventoryItemTrait::new(44, 600000),
                InventoryItemTrait::new(69, 320000),
                InventoryItemTrait::new(70, 500000),
                InventoryItemTrait::new(101, 40000),
                InventoryItemTrait::new(237, 10),
                InventoryItemTrait::new(238, 36),
                InventoryItemTrait::new(240, 8),
                InventoryItemTrait::new(243, 30),
                InventoryItemTrait::new(244, 12)
            ]
                .span()
        };
    }
    if module_type == 707 {
        return Recipe {
            host: 7,
            kind: 7,
            max: 1,
            time: 933120,
            inputs: array![
                InventoryItemTrait::new(68, 3000),
                InventoryItemTrait::new(147, 60),
                InventoryItemTrait::new(157, 60),
                InventoryItemTrait::new(158, 120),
                InventoryItemTrait::new(173, 20),
                InventoryItemTrait::new(210, 24),
                InventoryItemTrait::new(213, 63)
            ]
                .span()
        };
    }
    if module_type == 801 {
        return Recipe {
            host: 8,
            kind: 1,
            max: 4,
            time: 2592000,
            inputs: array![
                InventoryItemTrait::new(44, 750000),
                InventoryItemTrait::new(69, 625000),
                InventoryItemTrait::new(70, 750000),
                InventoryItemTrait::new(101, 125000),
                InventoryItemTrait::new(133, 1),
                InventoryItemTrait::new(235, 20),
                InventoryItemTrait::new(240, 40),
                InventoryItemTrait::new(243, 15),
                InventoryItemTrait::new(244, 10)
            ]
                .span()
        };
    }
    if module_type == 901 {
        return Recipe {
            host: 9,
            kind: 1,
            max: 4,
            time: 3628800,
            inputs: array![
                InventoryItemTrait::new(24, 75000),
                InventoryItemTrait::new(44, 1250000),
                InventoryItemTrait::new(56, 50000),
                InventoryItemTrait::new(69, 1000000),
                InventoryItemTrait::new(70, 1250000),
                InventoryItemTrait::new(101, 250000),
                InventoryItemTrait::new(133, 3),
                InventoryItemTrait::new(235, 60),
                InventoryItemTrait::new(240, 50),
                InventoryItemTrait::new(243, 60),
                InventoryItemTrait::new(244, 80)
            ]
                .span()
        };
    }
    if module_type == 908 {
        return Recipe {
            host: 9,
            kind: 8,
            max: 1,
            time: 1451520,
            inputs: array![
                InventoryItemTrait::new(24, 80000),
                InventoryItemTrait::new(42, 20000),
                InventoryItemTrait::new(56, 40000),
                InventoryItemTrait::new(74, 30000),
                InventoryItemTrait::new(131, 12000),
                InventoryItemTrait::new(149, 93),
                InventoryItemTrait::new(157, 40),
                InventoryItemTrait::new(209, 24),
                InventoryItemTrait::new(213, 20),
                InventoryItemTrait::new(221, 32)
            ]
                .span()
        };
    }
    if module_type == 1001 {
        return Recipe {
            host: 10,
            kind: 1,
            max: 2,
            time: 1555200,
            inputs: array![
                InventoryItemTrait::new(44, 100000),
                InventoryItemTrait::new(69, 25000),
                InventoryItemTrait::new(70, 25000),
                InventoryItemTrait::new(171, 100000),
                InventoryItemTrait::new(237, 1)
            ]
                .span()
        };
    }
    panic_with_felt252('unknown module type')
}

fn construction(building_type: u64) -> (Span<InventoryItem>, u64) {
    if building_type == 1 {
        return (
            array![
                InventoryItemTrait::new(44, 200000),
                InventoryItemTrait::new(69, 175000),
                InventoryItemTrait::new(70, 100000)
            ]
                .span(),
            864000
        );
    }
    if building_type == 2 {
        return (
            array![
                InventoryItemTrait::new(44, 162500),
                InventoryItemTrait::new(69, 195000),
                InventoryItemTrait::new(125, 1950),
                InventoryItemTrait::new(237, 1),
                InventoryItemTrait::new(243, 4)
            ]
                .span(),
            1347840
        );
    }
    if building_type == 3 {
        return (
            array![
                InventoryItemTrait::new(44, 360000),
                InventoryItemTrait::new(69, 180000),
                InventoryItemTrait::new(70, 120000),
                InventoryItemTrait::new(104, 1),
                InventoryItemTrait::new(237, 7),
                InventoryItemTrait::new(238, 1),
                InventoryItemTrait::new(240, 1),
                InventoryItemTrait::new(243, 10),
                InventoryItemTrait::new(244, 2)
            ]
                .span(),
            2488320
        );
    }
    if building_type == 4 {
        return (
            array![
                InventoryItemTrait::new(24, 840000),
                InventoryItemTrait::new(41, 180000),
                InventoryItemTrait::new(44, 300000),
                InventoryItemTrait::new(56, 180000),
                InventoryItemTrait::new(69, 60000),
                InventoryItemTrait::new(70, 180000),
                InventoryItemTrait::new(74, 15000),
                InventoryItemTrait::new(180, 75000),
                InventoryItemTrait::new(237, 10),
                InventoryItemTrait::new(238, 7),
                InventoryItemTrait::new(240, 2),
                InventoryItemTrait::new(243, 5)
            ]
                .span(),
            2073600
        );
    }
    if building_type == 5 {
        return (
            array![
                InventoryItemTrait::new(44, 450000),
                InventoryItemTrait::new(69, 550000),
                InventoryItemTrait::new(70, 350000),
                InventoryItemTrait::new(237, 2),
                InventoryItemTrait::new(238, 20),
                InventoryItemTrait::new(240, 4),
                InventoryItemTrait::new(243, 10),
                InventoryItemTrait::new(244, 3)
            ]
                .span(),
            2592000
        );
    }
    if building_type == 6 {
        return (
            array![
                InventoryItemTrait::new(44, 750000),
                InventoryItemTrait::new(69, 1000000),
                InventoryItemTrait::new(70, 500000),
                InventoryItemTrait::new(237, 4),
                InventoryItemTrait::new(238, 30),
                InventoryItemTrait::new(240, 5),
                InventoryItemTrait::new(243, 12),
                InventoryItemTrait::new(244, 3)
            ]
                .span(),
            4665600
        );
    }
    if building_type == 7 {
        return (
            array![
                InventoryItemTrait::new(44, 600000),
                InventoryItemTrait::new(69, 320000),
                InventoryItemTrait::new(70, 500000),
                InventoryItemTrait::new(101, 40000),
                InventoryItemTrait::new(237, 10),
                InventoryItemTrait::new(238, 36),
                InventoryItemTrait::new(240, 8),
                InventoryItemTrait::new(243, 30),
                InventoryItemTrait::new(244, 12)
            ]
                .span(),
            1866240
        );
    }
    if building_type == 8 {
        return (
            array![
                InventoryItemTrait::new(44, 750000),
                InventoryItemTrait::new(69, 625000),
                InventoryItemTrait::new(70, 750000),
                InventoryItemTrait::new(101, 125000),
                InventoryItemTrait::new(133, 3),
                InventoryItemTrait::new(235, 20),
                InventoryItemTrait::new(240, 40),
                InventoryItemTrait::new(243, 15),
                InventoryItemTrait::new(244, 10)
            ]
                .span(),
            2592000
        );
    }
    if building_type == 9 {
        return (
            array![
                InventoryItemTrait::new(24, 75000),
                InventoryItemTrait::new(44, 1250000),
                InventoryItemTrait::new(56, 50000),
                InventoryItemTrait::new(69, 1000000),
                InventoryItemTrait::new(70, 1250000),
                InventoryItemTrait::new(101, 250000),
                InventoryItemTrait::new(133, 3),
                InventoryItemTrait::new(235, 60),
                InventoryItemTrait::new(240, 50),
                InventoryItemTrait::new(243, 60),
                InventoryItemTrait::new(244, 80)
            ]
                .span(),
            3628800
        );
    }
    if building_type == 10 {
        return (
            array![
                InventoryItemTrait::new(44, 100000),
                InventoryItemTrait::new(69, 25000),
                InventoryItemTrait::new(70, 25000),
                InventoryItemTrait::new(171, 100000),
                InventoryItemTrait::new(237, 1)
            ]
                .span(),
            1555200
        );
    }
    panic_with_felt252('unknown building type')
}

fn slots(t: u64) -> u64 {
    assert(t > 0 && t <= 10, 'unknown building type');
    if t == 7 {
        5
    } else if t == 8 || t == 9 {
        4
    } else {
        2
    }
}

fn restoration(t: u64) -> (u64, u64) {
    let kind = if t >= 2 && t <= 6 {
        2
    } else {
        1
    };
    let count = if t == 7 {
        4
    } else if t == 8 || t == 9 {
        3
    } else {
        1
    };
    (t * 100 + kind, count)
}
