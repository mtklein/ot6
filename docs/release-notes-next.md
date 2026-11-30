# Next release

Add each player-visible change as one short paragraph. Describe the change
and its effect. Cite evidence in the commit message.

## What's changed

This release tries Octopath Traveler's own numbers for weaknesses and breaks.
It is a trial: a later release may go back.

- A hit on a weakness of an enemy that is not broken does 1.3x damage. Until
  now a shielded enemy took half damage, and FF6's double for an elemental
  weakness stacked with the break's double, up to 8x.
- Shields no longer reduce damage. A hit on no weakness does normal damage.
- Every hit on a broken enemy does 2x damage, on a weakness or not, with no
  1.3x on top. The hit that breaks it still counts as a hit on an unbroken
  enemy; the hits after it, the rest of a multi-hit attack included, do 2x.
- Your party still takes FF6's double damage from an element it is weak to.
- Celes's stronger blades now multiply the weakness's damage by 1.5x
  (Fire 2 Blade) and 2x (Fire 3 Blade).
- Weaknesses are shown in one order everywhere, Octopath's: Sword, Spear,
  Dagger, Katana, Ranged, Blunt, then Fire, Ice, Bolt, Wind, Pearl, Poison,
  Earth, Water. Under each enemy the weapon types now come before the
  elements. The Beginner's House, this guide and the booklet use the same
  order.
- The six weapon-type icons are FF6's own item icons again: the sword, the
  lance, the dagger, the katana, the throwing star and the rod (its head now
  white, so it does not look like an unfound "?"). They show in battle and
  before every weapon's name.
- Fights are faster and need fewer breaks. On the automated playthrough,
  battles won without breaking anything went from 58% to 79%, the party
  took about a quarter fewer actions a battle (8.2 to 6.3), and boss fights
  took about a fifth fewer actions (21 to 16).

## Saves

Saves from v0.28 and later load in this release. A save from before v0.44
starts with no esper progress. A save from before v0.51 keeps its revealed
weaknesses, each shown as the new type that weakness became for that
monster; a few early enemies show two types or lose one, which is found
again by hitting them.
