use cmp::min;
use influence::{components, config};
use influence::components::{Crew, PendingFood};
use influence::common::crew::{CrewDetailsTrait, time_since_fed};
use influence::types::{Entity, EntityTrait};

fn assert_arrived(crew: Entity, now: u64) {
    if !influence::common::logistics::enabled() { return; }
    if let Option::Some(pending) = components::get::<PendingFood>(crew.path()) {
        assert(now >= pending.effective_at, 'food resupply in progress');
    }
}

fn effective_last_fed(crew: Entity, current_last_fed: u64, now: u64) -> u64 {
    if !influence::common::logistics::enabled() { return current_last_fed; }
    if let Option::Some(pending) = components::get::<PendingFood>(crew.path()) {
        if now < pending.effective_at { return pending.previous_last_fed; }
    }
    current_last_fed
}

fn schedule(crew: Entity, ref data: Crew, amount: u64, effective_at: u64) {
    let mut details = CrewDetailsTrait::new(crew);
    let count: u64 = data.roster.len().into();
    let remaining = details.current_food(effective_at);
    let food = (remaining * count + amount) / count;
    assert(food <= config::get('CREWMATE_FOOD_PER_YEAR').try_into().unwrap(), 'food limit exceeded');
    let previous_last_fed = data.last_fed;
    data.last_fed = effective_at - min(time_since_fed(food, details.consume_mod()), effective_at);
    components::set::<PendingFood>(crew.path(), PendingFood { effective_at, previous_last_fed });
}
