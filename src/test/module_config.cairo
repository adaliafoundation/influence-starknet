// Test fixture for the configured SDK catalog. Production reads ModuleType and ProcessType storage.
use influence::components::{self, InventoryType, ModuleType, ProcessType};
use influence::types::InventoryItemTrait;

fn seed() {
    components::set::<
        InventoryType,
    >(
        array![20].span(),
        InventoryType {
            mass: 1125899906842623,
            volume: 1125899906842623,
            modifiable: false,
            products: array![].span(),
        },
    );
    components::set::<
        ModuleType,
    >(array![101].span(), ModuleType { host: 1, kind: 1, max: 2, process_type: 10101 });
    components::set::<
        ProcessType,
    >(
        array![10101].span(),
        ProcessType {
            setup_time: 864000,
            recipe_time: 0,
            batched: false,
            processor_type: 0,
            inputs: array![
                InventoryItemTrait::new(44, 200000), InventoryItemTrait::new(69, 175000),
                InventoryItemTrait::new(70, 100000)
            ]
                .span(),
            outputs: array![].span(),
        },
    );
    components::set::<
        ModuleType,
    >(array![202].span(), ModuleType { host: 2, kind: 2, max: 2, process_type: 10202 });
    components::set::<
        ProcessType,
    >(
        array![10202].span(),
        ProcessType {
            setup_time: 725760,
            recipe_time: 0,
            batched: false,
            processor_type: 0,
            inputs: array![
                InventoryItemTrait::new(44, 87500), InventoryItemTrait::new(69, 105000),
                InventoryItemTrait::new(125, 1050), InventoryItemTrait::new(243, 2)
            ]
                .span(),
            outputs: array![].span(),
        },
    );
    components::set::<
        ModuleType,
    >(array![203].span(), ModuleType { host: 2, kind: 3, max: 2, process_type: 10203 });
    components::set::<
        ProcessType,
    >(
        array![10203].span(),
        ProcessType {
            setup_time: 1244160,
            recipe_time: 0,
            batched: false,
            processor_type: 0,
            inputs: array![
                InventoryItemTrait::new(44, 300000), InventoryItemTrait::new(69, 220000),
                InventoryItemTrait::new(70, 60000), InventoryItemTrait::new(97, 10000),
                InventoryItemTrait::new(132, 2000), InventoryItemTrait::new(145, 16),
                InventoryItemTrait::new(169, 2000), InventoryItemTrait::new(206, 80),
                InventoryItemTrait::new(209, 24), InventoryItemTrait::new(213, 20),
                InventoryItemTrait::new(215, 12), InventoryItemTrait::new(243, 8)
            ]
                .span(),
            outputs: array![].span(),
        },
    );
    components::set::<
        ModuleType,
    >(array![302].span(), ModuleType { host: 3, kind: 2, max: 2, process_type: 10302 });
    components::set::<
        ProcessType,
    >(
        array![10302].span(),
        ProcessType {
            setup_time: 1658880,
            recipe_time: 0,
            batched: false,
            processor_type: 0,
            inputs: array![
                InventoryItemTrait::new(44, 240000), InventoryItemTrait::new(69, 120000),
                InventoryItemTrait::new(70, 80000), InventoryItemTrait::new(104, 1),
                InventoryItemTrait::new(237, 5), InventoryItemTrait::new(238, 1),
                InventoryItemTrait::new(240, 1), InventoryItemTrait::new(243, 6),
                InventoryItemTrait::new(244, 2)
            ]
                .span(),
            outputs: array![].span(),
        },
    );
    components::set::<
        ModuleType,
    >(array![303].span(), ModuleType { host: 3, kind: 3, max: 2, process_type: 10303 });
    components::set::<
        ProcessType,
    >(
        array![10303].span(),
        ProcessType {
            setup_time: 2488320,
            recipe_time: 0,
            batched: false,
            processor_type: 0,
            inputs: array![
                InventoryItemTrait::new(44, 800000), InventoryItemTrait::new(69, 320000),
                InventoryItemTrait::new(97, 20000), InventoryItemTrait::new(121, 2500),
                InventoryItemTrait::new(133, 12), InventoryItemTrait::new(145, 24),
                InventoryItemTrait::new(149, 16), InventoryItemTrait::new(172, 80000),
                InventoryItemTrait::new(209, 160), InventoryItemTrait::new(213, 50),
                InventoryItemTrait::new(221, 48), InventoryItemTrait::new(243, 20)
            ]
                .span(),
            outputs: array![].span(),
        },
    );
    components::set::<
        ModuleType,
    >(array![306].span(), ModuleType { host: 3, kind: 6, max: 1, process_type: 10306 });
    components::set::<
        ProcessType,
    >(
        array![10306].span(),
        ProcessType {
            setup_time: 622080,
            recipe_time: 0,
            batched: false,
            processor_type: 0,
            inputs: array![
                InventoryItemTrait::new(68, 800), InventoryItemTrait::new(97, 4000),
                InventoryItemTrait::new(121, 2000), InventoryItemTrait::new(149, 3),
                InventoryItemTrait::new(172, 12000), InventoryItemTrait::new(209, 80),
                InventoryItemTrait::new(213, 11), InventoryItemTrait::new(221, 16)
            ]
                .span(),
            outputs: array![].span(),
        },
    );
    components::set::<
        ModuleType,
    >(array![402].span(), ModuleType { host: 4, kind: 2, max: 2, process_type: 10402 });
    components::set::<
        ProcessType,
    >(
        array![10402].span(),
        ProcessType {
            setup_time: 1382400,
            recipe_time: 0,
            batched: false,
            processor_type: 0,
            inputs: array![
                InventoryItemTrait::new(24, 560000), InventoryItemTrait::new(41, 120000),
                InventoryItemTrait::new(44, 200000), InventoryItemTrait::new(56, 120000),
                InventoryItemTrait::new(69, 40000), InventoryItemTrait::new(70, 120000),
                InventoryItemTrait::new(74, 10000), InventoryItemTrait::new(180, 50000),
                InventoryItemTrait::new(237, 6), InventoryItemTrait::new(238, 5),
                InventoryItemTrait::new(240, 1), InventoryItemTrait::new(243, 3)
            ]
                .span(),
            outputs: array![].span(),
        },
    );
    components::set::<
        ModuleType,
    >(array![403].span(), ModuleType { host: 4, kind: 3, max: 2, process_type: 10403 });
    components::set::<
        ProcessType,
    >(
        array![10403].span(),
        ProcessType {
            setup_time: 2073600,
            recipe_time: 0,
            batched: false,
            processor_type: 0,
            inputs: array![
                InventoryItemTrait::new(24, 1680000), InventoryItemTrait::new(41, 300000),
                InventoryItemTrait::new(44, 600000), InventoryItemTrait::new(56, 360000),
                InventoryItemTrait::new(70, 540000), InventoryItemTrait::new(131, 12000),
                InventoryItemTrait::new(149, 16), InventoryItemTrait::new(172, 30000),
                InventoryItemTrait::new(180, 150000), InventoryItemTrait::new(209, 120),
                InventoryItemTrait::new(221, 48), InventoryItemTrait::new(243, 12)
            ]
                .span(),
            outputs: array![].span(),
        },
    );
    components::set::<
        ModuleType,
    >(array![406].span(), ModuleType { host: 4, kind: 6, max: 1, process_type: 10406 });
    components::set::<
        ProcessType,
    >(
        array![10406].span(),
        ProcessType {
            setup_time: 518400,
            recipe_time: 0,
            batched: false,
            processor_type: 0,
            inputs: array![
                InventoryItemTrait::new(24, 6000), InventoryItemTrait::new(42, 2000),
                InventoryItemTrait::new(121, 1000), InventoryItemTrait::new(131, 2000),
                InventoryItemTrait::new(172, 8000), InventoryItemTrait::new(209, 60),
                InventoryItemTrait::new(213, 20), InventoryItemTrait::new(221, 24)
            ]
                .span(),
            outputs: array![].span(),
        },
    );
    components::set::<
        ModuleType,
    >(array![502].span(), ModuleType { host: 5, kind: 2, max: 2, process_type: 10502 });
    components::set::<
        ProcessType,
    >(
        array![10502].span(),
        ProcessType {
            setup_time: 2592000,
            recipe_time: 0,
            batched: false,
            processor_type: 0,
            inputs: array![
                InventoryItemTrait::new(44, 450000), InventoryItemTrait::new(69, 550000),
                InventoryItemTrait::new(70, 350000), InventoryItemTrait::new(237, 2),
                InventoryItemTrait::new(238, 20), InventoryItemTrait::new(240, 4),
                InventoryItemTrait::new(243, 10), InventoryItemTrait::new(244, 3)
            ]
                .span(),
            outputs: array![].span(),
        },
    );
    components::set::<
        ModuleType,
    >(array![503].span(), ModuleType { host: 5, kind: 3, max: 2, process_type: 10503 });
    components::set::<
        ProcessType,
    >(
        array![10503].span(),
        ProcessType {
            setup_time: 3110400,
            recipe_time: 0,
            batched: false,
            processor_type: 0,
            inputs: array![
                InventoryItemTrait::new(44, 1080000), InventoryItemTrait::new(68, 2000),
                InventoryItemTrait::new(69, 1100000), InventoryItemTrait::new(70, 700000),
                InventoryItemTrait::new(97, 15000), InventoryItemTrait::new(145, 80),
                InventoryItemTrait::new(173, 100), InventoryItemTrait::new(186, 200),
                InventoryItemTrait::new(206, 400), InventoryItemTrait::new(213, 100),
                InventoryItemTrait::new(215, 120), InventoryItemTrait::new(243, 24)
            ]
                .span(),
            outputs: array![].span(),
        },
    );
    components::set::<
        ModuleType,
    >(array![506].span(), ModuleType { host: 5, kind: 6, max: 1, process_type: 10506 });
    components::set::<
        ProcessType,
    >(
        array![10506].span(),
        ProcessType {
            setup_time: 777600,
            recipe_time: 0,
            batched: false,
            processor_type: 0,
            inputs: array![
                InventoryItemTrait::new(68, 500), InventoryItemTrait::new(122, 8000),
                InventoryItemTrait::new(132, 1500), InventoryItemTrait::new(145, 12),
                InventoryItemTrait::new(173, 8), InventoryItemTrait::new(186, 20),
                InventoryItemTrait::new(206, 80), InventoryItemTrait::new(213, 12),
                InventoryItemTrait::new(215, 12)
            ]
                .span(),
            outputs: array![].span(),
        },
    );
    components::set::<
        ModuleType,
    >(array![602].span(), ModuleType { host: 6, kind: 2, max: 2, process_type: 10602 });
    components::set::<
        ProcessType,
    >(
        array![10602].span(),
        ProcessType {
            setup_time: 4665600,
            recipe_time: 0,
            batched: false,
            processor_type: 0,
            inputs: array![
                InventoryItemTrait::new(44, 750000), InventoryItemTrait::new(69, 1000000),
                InventoryItemTrait::new(70, 500000), InventoryItemTrait::new(237, 4),
                InventoryItemTrait::new(238, 30), InventoryItemTrait::new(240, 5),
                InventoryItemTrait::new(243, 12), InventoryItemTrait::new(244, 3)
            ]
                .span(),
            outputs: array![].span(),
        },
    );
    components::set::<
        ModuleType,
    >(array![604].span(), ModuleType { host: 6, kind: 4, max: 2, process_type: 10604 });
    components::set::<
        ProcessType,
    >(
        array![10604].span(),
        ProcessType {
            setup_time: 5598720,
            recipe_time: 0,
            batched: false,
            processor_type: 0,
            inputs: array![
                InventoryItemTrait::new(44, 1800000), InventoryItemTrait::new(69, 2050000),
                InventoryItemTrait::new(70, 1000000), InventoryItemTrait::new(133, 12),
                InventoryItemTrait::new(145, 100), InventoryItemTrait::new(173, 160),
                InventoryItemTrait::new(186, 400), InventoryItemTrait::new(206, 600),
                InventoryItemTrait::new(213, 160), InventoryItemTrait::new(215, 180),
                InventoryItemTrait::new(243, 30), InventoryItemTrait::new(244, 8)
            ]
                .span(),
            outputs: array![].span(),
        },
    );
    components::set::<
        ModuleType,
    >(array![605].span(), ModuleType { host: 6, kind: 5, max: 2, process_type: 10605 });
    components::set::<
        ProcessType,
    >(
        array![10605].span(),
        ProcessType {
            setup_time: 5598720,
            recipe_time: 0,
            batched: false,
            processor_type: 0,
            inputs: array![
                InventoryItemTrait::new(44, 1800000), InventoryItemTrait::new(68, 4000),
                InventoryItemTrait::new(69, 2180000), InventoryItemTrait::new(70, 1000000),
                InventoryItemTrait::new(101, 200000), InventoryItemTrait::new(133, 24),
                InventoryItemTrait::new(145, 120), InventoryItemTrait::new(147, 60),
                InventoryItemTrait::new(173, 80), InventoryItemTrait::new(210, 12),
                InventoryItemTrait::new(243, 24), InventoryItemTrait::new(244, 12)
            ]
                .span(),
            outputs: array![].span(),
        },
    );
    components::set::<
        ModuleType,
    >(array![606].span(), ModuleType { host: 6, kind: 6, max: 1, process_type: 10606 });
    components::set::<
        ProcessType,
    >(
        array![10606].span(),
        ProcessType {
            setup_time: 2332800,
            recipe_time: 0,
            batched: false,
            processor_type: 0,
            inputs: array![
                InventoryItemTrait::new(68, 1000), InventoryItemTrait::new(101, 8000),
                InventoryItemTrait::new(133, 4), InventoryItemTrait::new(145, 24),
                InventoryItemTrait::new(173, 58), InventoryItemTrait::new(186, 40),
                InventoryItemTrait::new(206, 120), InventoryItemTrait::new(213, 60),
                InventoryItemTrait::new(215, 24)
            ]
                .span(),
            outputs: array![].span(),
        },
    );
    components::set::<
        ModuleType,
    >(array![701].span(), ModuleType { host: 7, kind: 1, max: 5, process_type: 10701 });
    components::set::<
        ProcessType,
    >(
        array![10701].span(),
        ProcessType {
            setup_time: 1866240,
            recipe_time: 0,
            batched: false,
            processor_type: 0,
            inputs: array![
                InventoryItemTrait::new(44, 600000), InventoryItemTrait::new(69, 320000),
                InventoryItemTrait::new(70, 500000), InventoryItemTrait::new(101, 40000),
                InventoryItemTrait::new(237, 10), InventoryItemTrait::new(238, 36),
                InventoryItemTrait::new(240, 8), InventoryItemTrait::new(243, 30),
                InventoryItemTrait::new(244, 12)
            ]
                .span(),
            outputs: array![].span(),
        },
    );
    components::set::<
        ModuleType,
    >(array![707].span(), ModuleType { host: 7, kind: 7, max: 1, process_type: 10707 });
    components::set::<
        ProcessType,
    >(
        array![10707].span(),
        ProcessType {
            setup_time: 933120,
            recipe_time: 0,
            batched: false,
            processor_type: 0,
            inputs: array![
                InventoryItemTrait::new(68, 3000), InventoryItemTrait::new(147, 60),
                InventoryItemTrait::new(157, 60), InventoryItemTrait::new(158, 120),
                InventoryItemTrait::new(173, 20), InventoryItemTrait::new(210, 24),
                InventoryItemTrait::new(213, 63)
            ]
                .span(),
            outputs: array![].span(),
        },
    );
    components::set::<
        ModuleType,
    >(array![801].span(), ModuleType { host: 8, kind: 1, max: 4, process_type: 10801 });
    components::set::<
        ProcessType,
    >(
        array![10801].span(),
        ProcessType {
            setup_time: 2592000,
            recipe_time: 0,
            batched: false,
            processor_type: 0,
            inputs: array![
                InventoryItemTrait::new(44, 750000), InventoryItemTrait::new(69, 625000),
                InventoryItemTrait::new(70, 750000), InventoryItemTrait::new(101, 125000),
                InventoryItemTrait::new(133, 1), InventoryItemTrait::new(235, 20),
                InventoryItemTrait::new(240, 40), InventoryItemTrait::new(243, 15),
                InventoryItemTrait::new(244, 10)
            ]
                .span(),
            outputs: array![].span(),
        },
    );
    components::set::<
        ModuleType,
    >(array![901].span(), ModuleType { host: 9, kind: 1, max: 4, process_type: 10901 });
    components::set::<
        ProcessType,
    >(
        array![10901].span(),
        ProcessType {
            setup_time: 3628800,
            recipe_time: 0,
            batched: false,
            processor_type: 0,
            inputs: array![
                InventoryItemTrait::new(24, 75000), InventoryItemTrait::new(44, 1250000),
                InventoryItemTrait::new(56, 50000), InventoryItemTrait::new(69, 1000000),
                InventoryItemTrait::new(70, 1250000), InventoryItemTrait::new(101, 250000),
                InventoryItemTrait::new(133, 3), InventoryItemTrait::new(235, 60),
                InventoryItemTrait::new(240, 50), InventoryItemTrait::new(243, 60),
                InventoryItemTrait::new(244, 80)
            ]
                .span(),
            outputs: array![].span(),
        },
    );
    components::set::<
        ModuleType,
    >(array![908].span(), ModuleType { host: 9, kind: 8, max: 1, process_type: 10908 });
    components::set::<
        ProcessType,
    >(
        array![10908].span(),
        ProcessType {
            setup_time: 1451520,
            recipe_time: 0,
            batched: false,
            processor_type: 0,
            inputs: array![
                InventoryItemTrait::new(24, 80000), InventoryItemTrait::new(42, 20000),
                InventoryItemTrait::new(56, 40000), InventoryItemTrait::new(74, 30000),
                InventoryItemTrait::new(131, 12000), InventoryItemTrait::new(149, 93),
                InventoryItemTrait::new(157, 40), InventoryItemTrait::new(209, 24),
                InventoryItemTrait::new(213, 20), InventoryItemTrait::new(221, 32)
            ]
                .span(),
            outputs: array![].span(),
        },
    );
    components::set::<
        ModuleType,
    >(array![1001].span(), ModuleType { host: 10, kind: 1, max: 2, process_type: 11001 });
    components::set::<
        ProcessType,
    >(
        array![11001].span(),
        ProcessType {
            setup_time: 1555200,
            recipe_time: 0,
            batched: false,
            processor_type: 0,
            inputs: array![
                InventoryItemTrait::new(44, 100000), InventoryItemTrait::new(69, 25000),
                InventoryItemTrait::new(70, 25000), InventoryItemTrait::new(171, 100000),
                InventoryItemTrait::new(237, 1)
            ]
                .span(),
            outputs: array![].span(),
        },
    );
}
