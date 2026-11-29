# Ревью арт-директора (независимые агенты), волна 4

Эталон: orders-w4/STYLE_MASTER_ref.png. Проверка: стиль, силуэт, масштаб и линия земли, сетка/обрезка/кадры, оригинальность, славянский миф.

Листов проверено: 85. Сейчас REDO: 8.

Розовые глаза не критичны: фон в игре вырезается заливкой от краёв.

| Лист | Вердикт | Причина | Попытки до этого |
|---|---|---|---|
| enf_crawler_windup | ACCEPT | 3 frames, faces left, on-style ink and palette. Frame 3 reads like the start of a lunge more than a low crouch; acceptable. |  |
| enf_bognitsa_death | ACCEPT | 6 frames, clean slump into a flat moss heap on a steady ground line, eye fades. Original, folk-bog feel. |  |
| enf_crawler_attack | ACCEPT | 4 frames, bite in frame 2, consistent scale. Frame 1 snout sits close to the left edge; trim or pad. |  |
| enf_crawler_death | ACCEPT | Legs buckle and it slumps flat, marks fading. It lies on its belly instead of rolling onto its side. Edges 8-9px, gaps ~14px are tight. | REDO: Glyphs turn yellow, not green as on other crawler sheets. It sinks belly-down instead of rolling onto its side, and the marks never fade. |
| enf_shishiga_idle | ACCEPT | 4 frames, steady crouch with a blink and on-style flat fill. Throat bulge is barely visible; could be pushed more. |  |
| enf_shishiga_move | ACCEPT | 6 hop frames, faces left, steady scale. Faint magenta/pink fringe on frames 1-2 edges needs cleanup. |  |
| enf_shishiga_windup | ACCEPT | 3 frames, crouch gets lower and ends fully coiled, same ground line, design matches idle/hurt. Good. | REDO: Frames 2-3 are a stretched lunge with one arm flung back and feet leaving the ground line; this is not a crouch before the pounce. Spikier hair than idle. |
| enf_crawler_charge | ACCEPT | Gallop stretch and gather read well, paws near the ground line. Frame 1 is 8px from the left edge and the gap between frames 2 and 3 is ~11px. | REDO: No real gallop: legs stay bunched like a crouched walk, with no extended stride. Small scale, yellow glyphs mismatch other crawler sheets. |
| enf_crawler_hurt | ACCEPT | 2 frames, clear recoil then recovery, on-style. Figure is drawn larger than other crawler sheets; normalize scale on import. |  |
| enf_shishiga_attack | ACCEPT | 4 frames, airborne pounce in frame 2, landing frame 4. Body is a bit taller and leaner than idle; mouth could open wider. |  |
| enf_shishiga_cling | REDO | Finger and toe webbing is see-through magenta in every frame and frame 1's wristband is pink, so pink will show in game. Limbs dangle rather than wrap. | REDO: It stands on the ground reaching forward, not clinging at chest height with limbs wrapped around a victim. Wrong pose for the mechanic. |
| enf_balvan_hurt | ACCEPT | 2 frames, faces left, on-model and on-style; frame 1 recoil reads well. Pained face can't show through the hood, but the motion is clear. |  |
| enf_thrower_throw | ACCEPT | 4 clean frames: grab, pull back, hurl left with mud leaving the hand, follow-through. Frame 1 mud lump sits close to the left edge; check margin. |  |
| enf_thrower_hurt | ACCEPT | 2 frames, faces left, head snaps back with a pained face, consistent ground line. Fine. |  |
| enf_thrower_death | ACCEPT | 6 frames that read well, ending in a bone/rag pile. Cloak is a darker red than the other thrower sheets, gaps are tight, and last frame is near the right edge. |  |
| enf_vodyanitsa_idle | ACCEPT | 4 consistent frames, feet planted, hair sways. Wreath, hair and drowned-maiden look fit the rusalka myth well. |  |
| enf_vodyanitsa_move | ACCEPT | 6-frame barefoot walk to the left with hair trailing right, consistent scale. Frame 1 is fairly close to the left edge. |  |
| enf_vodyanitsa_windup | ACCEPT | 3 frames, clawed hand pulled back, hair rising, wide gaps and consistent design. Slightly larger scale than idle; normalise it in the pipeline. | REDO: Frame 2 is already a forward strike and frame 3 goes back to frame 1. No pull-back build-up, and the last frame isn't the fully cocked pose. |
| enf_vodyanitsa_attack | ACCEPT | 4 frames, claw forward to the left in frames 2-3. The whip of wet hair lashing forward is missing. Small polish only. |  |
| enf_vodyanitsa_song | ACCEPT | Mouth opens, hands go to chest then spread, teal wave arcs. Frame 6's inner arc has a pink semi-transparent tint; check that the waves stay in their frames. | REDO: Sound waves have magenta-pink cores that chroma-keying will eat. They also float in the gaps between figures (frame 4 nearly bridges to frame 3), which breaks slicing. |
| enf_vodyanitsa_death | ACCEPT | 6 frames: kneel, collapse, melt into a puddle with the wreath. Legs and skirt suddenly turn bright teal-green in frames 2-3, a slight design jump. |  |
| enf_bognitsa_idle | ACCEPT (решение владельца: утверждённый облик) | Bird-skull beak mask reads as a plague doctor or skull mask, not a Slavic bog woman. Otherwise consistent 4 frames with a blink and moss sway. |  |
| bf_yaga_intro | ACCEPT | 8 frames, faces left, on-style, steady ground line. Notes: no doorway shadow at the start, and the apron and pestle differ slightly from the idle model. |  |
| bf_yaga_hurt | ACCEPT | Strong backward recoil with pained face, recovery frame reads well; good gaps. Note: boots instead of lapti, much larger source scale than other Yaga sheets. | REDO: Off-model vs idle: no apron, plain stick staff, different pestle, much larger scale. Frame 1 leans forward instead of recoiling backward to the right. |
| bf_yaga_death | ACCEPT | 8 frames, on-model, faces left, clean fall to a crumbling heap on a steady ground line. Small note: final heap/skull reads a bit tiny. |  |
| bf_yaga_hut_idle | ACCEPT | 6 frames, consistent, window Yaga present. Notes: legs thin and spindly, frames 4/6 read like walking steps; could serve as the hut model sheet. |  |
| bf_yaga_hut_stomp_w | REDO | Hut design differs from the other hut sheets (squat cube, short legs). Leg not raised high, no lean back, and frame 4 drops back to neutral. |  |
| bf_yaga_hut_stomp | REDO | Hut has grown human arms with clawed hands, and its roof skull and cross differ from hut_idle. Off-model; stomp action itself is fine. | REDO: Action and dust burst read well, but the hut is yet another design (dark logs, different roof and skull placement) that doesn't match idle or the other hut sheets. |
| bf_yaga_hut_kick_w | REDO | Frame 3 is a forward kick, not a wind-up. Off-model again (feathered thighs, brown roof) compared with the other hut sheets. |  |
| bf_yaga_hut_kick | REDO | Window shows a crow instead of the Yaga silhouette. Hut design differs from the other sheets. The kick motion itself reads fine. |  |
| enf_bognitsa_move | ACCEPT | Matches idle design and style, 6 frames, clean gaps. The shuffle is very subtle (frames nearly identical); legs and sway could read stronger. Polish only. | REDO: Off-model: a shorter, upright cloaked figure with visible legs, unlike the cone-robed Bognitsa in her other sheets. The 6 frames are almost identical, so the walk barely reads. |
| enf_bognitsa_windup | ACCEPT | 3 frames, faces left, style and ground line consistent, claws pull back clearly. Note: the glowing eyes are near-magenta and may be erased when the background is keyed out. |  |
| enf_bognitsa_attack | ACCEPT | 4 frames, the two-hand grab to the left reads in frame 2, consistent scale and puddle. Same near-magenta eye keying risk. |  |
| enf_bognitsa_dive | ACCEPT | Sinks clearly over 4 frames, ground line holds, frame 4 is the empty puddle. Note: lily pads instead of floating moss; longer hair than in other sheets. |  |
| enf_bognitsa_surface | ACCEPT | Rises steadily over 4 frames, consistent ground line. Note: frame 1 already shows the head and beak rather than only moss on the puddle. |  |
| enf_bognitsa_hummock | ACCEPT | 2 frames, readable low mossy mound, no face. Note: the tiny glow in frame 2 is magenta and will key out; recolor it amber or green. |  |
| enf_bognitsa_bubble | ACCEPT | 2 frames, the bubbles grow in frame 2 and match the hummock. Note: a few small pinkish bubbles near the top are at risk of keying out. |  |
| enf_vodyanitsa_hurt | ACCEPT | 2 frames, faces left, frame 1 recoils with a pained face, consistent and on-style. Note: the magenta eyes are a keying risk. |  |
| enf_bognitsa_hurt | ACCEPT | 2 frames, recoil and a pained open mouth in frame 1, consistent ground line and design. Note: the eyes are a keying risk. |  |
| enf_crawler_idle | ACCEPT | 4 frames, faces left, strong bear-wolf silhouette, consistent. Note: tight gaps and frame 1 near the left edge; the pink mouth interior is a keying risk. |  |
| enf_crawler_move | ACCEPT | Good bear-like alternating walk, matching idle. Gaps are tight (~15px at 1200 px). Rune marks are yellower and the moss duller than idle. | REDO: Off-model next to the idle sheet (pale belly, flatter mane, thinner line). Gaps are very tight, frames nearly touch, and frame 1 sits at the left edge. |
| enf_kikimora_throw | ACCEPT | On-model, 4 frames, left-facing, consistent ground line. Polish: the ball only leaves her hand in frame 2, and frame 3 has no ball in flight. |  |
| enf_bloat_explode | REDO | The body never bursts: the skull and belly stay whole through frames 2-4 with gas pasted on top. No rag bits, and frame 4 reads as a reversal. Frame 2's splash nearly touches frame 3. | REDO: The gas clouds in frames 3-4 are semi-transparent and blend pink with the magenta background, so they won't key cleanly. Needs opaque gas with a hard edge. |
| enf_kikimora_pend_w | ACCEPT | Ends with the spindle raised high, but above the head more than behind it, and the body barely twists. Frame 1's spindle tip is 5px from the left edge. | REDO: Frame 4 thrusts the spindle forward instead of holding it high-back. Its tip nearly touches frame 3. The wind-up never ends cocked. |
| enf_kikimora_pend | ACCEPT | High-to-low arc reads, style and scale are consistent. Polish: frames 3-4 are almost identical, and the spindle tips come close to the neighbouring figures. |  |
| enf_kikimora_lunge_w | ACCEPT | Crouch gets steadily lower with the spindle at the hip, ending fully cocked. Ground line stays put and the design matches. Frame 4's spindle tip is about 10px from the right edge. | REDO: Frame 3 raises the spindle overhead, which breaks the low crouch with the weapon at the hip. The coil doesn't build steadily, and frame 1 has a stray red smear. |
| enf_kikimora_lunge | ACCEPT | Stab to the left reads, ground line consistent. Polish: the frame 1 spindle tip is very close to the left edge, and gaps between frames are tight. |  |
| enf_kikimora_wave_w | ACCEPT | Both arms end high and the water rises clearly in solid green. Small design drift: extra wheel medallions on the belt compared with her other sheets. | REDO: Frame 4 drops back to a neutral pose with no water, so the wind-up doesn't end with both arms high. Frame 3 has only one arm raised. |
| enf_kikimora_wave | ACCEPT | Raise, slam, wave rising left all read clearly; one spindle, design consistent. Note: wave gaps to previous figure are tight (~20px). | REDO: Frame 1 shows two spindles, one in each hand (a doubled prop). She doesn't really slam both hands down. The wave itself is good. |
| enf_kikimora_summon_w | ACCEPT | Spindle clutched to chest, hunched, eye glow builds; design matches idle. Minor: frames very similar, bead necklace inconsistent in frame 4. | REDO: Frame 3 thrusts the spindle forward instead of holding it to her chest, and its tip almost touches frame 2. The eye glow doesn't get brighter. |
| enf_kikimora_summon | ACCEPT | Green swamp-light wisps rise well and on-style. Polish: only one arm is spread, and the frame 3 flames sit close to frame 2's hand. |  |
| enf_kikimora_roar | ACCEPT | 6 frames, consistent scream build-up and scale. Polish: only one arm spreads, hair barely flies back, gaps are tight, and the frame 1 beak is near the left edge. |  |
| enf_shishiga_hurt | ACCEPT | 2 frames, faces left, recoil with pained face then recovery, on-style ink and cel fill; reads well. Ground line is consistent. |  |
| enf_shishiga_death | REDO | Frames 4 and 5 almost touch (about 3px gap) and frame 6 is about 4px from the right edge. The flip onto its back itself reads well. | REDO: Frames 4-6 nearly touch (gap far under 80 px), frame 1 is near the left edge, and the design (hair, eye, proportions) is off-model from the hurt sheet. |
| enf_bloat_idle | ACCEPT | 4 frames, faces left, gentle bob, consistent. Note: the eye glow is near #FF00FF and risks keying out, so recolor it or key by flood fill. |  |
| enf_bloat_move | ACCEPT | 4 frames, leans left with weed trailing right, consistent scale. Frame 1 is close to the left edge but not cropped. Same magenta-eye keying risk. |  |
| enf_bloat_windup | ACCEPT | 4 frames, belly swells and skull tips back to suck in air, clear. Small "strain" tick marks are fine. Same magenta-eye keying risk. |  |
| enf_bloat_inflate | ACCEPT | 4 frames, steady swelling progression, same height and ground, faces left, good gaps. Same magenta-eye keying risk. |  |
| enf_bloat_hurt | ACCEPT | 2 frames, faces left. The pained face is weak and the body is rounder than the other bloat sheets, but it is still on-model enough. Same magenta-eye keying risk. |  |
| enf_bloat_death | ACCEPT | 4 frames: puncture, deflate, then the flat skin and skull on the ground. Clear and on-style. Same magenta-eye keying risk. |  |
| enf_kikimora_idle | ACCEPT | 6 frames, feet planted, subtle sway and finger twitch, faces left, strong Slavic costume. Gaps are tight but separate. Check ~80 px at full size. |  |
| enf_kikimora_move | ACCEPT | 6-frame creeping walk to the left, consistent. Minor: frame 4 has a magenta tint bleeding onto the robe, and the spindle grip differs slightly from idle. |  |
| enf_kikimora_throw_w | ACCEPT | 4 frames: scoops the glowing slime and pulls it back over her shoulder, reads well. Note: stockier and larger scale than the idle/move sheets, so match the scale in the engine. |  |
| zhdan_idle | ACCEPT | Faces right, stocky, style and ground line match across frames; 3/4 view rather than profile and about 3.5 heads tall; minor. |  |
| zhdan_run | ACCEPT (решение владельца: оставить как есть) | 8 correct frames facing right, but gaps are only about 8 px at full size and the cape is 5 px from the image edges. |  |
| enf_balvan_idle | ACCEPT | Clean 4-frame breathing loop, faces left, consistent scale and ground, folk straw-idol look; the glowing-eyed hood is slightly Jawa-like. |  |
| enf_balvan_move | ACCEPT | Readable stomping 6-frame walk that matches idle. Club barely swings; gaps are tight (~17px at 1200 px) and frame 1 is 12px from the left edge. | REDO: Walk cycle itself is good, but neighbouring frames are only 8-12 px apart (80 required); risk of merging. |
| enf_balvan_windup | ACCEPT | 3 frames, club rises to full; one-handed rather than two-handed, and drawn about 15% larger than idle. Note only. |  |
| enf_balvan_attack | ACCEPT | Club up, ground smash with dirt, follow-through, recover all readable and consistent with idle. Minor: frames 3 and 4 almost identical. | REDO: Frame 1 fist is about 7 px from frame 2's debris, so auto-slicing finds 5 pieces; frames 2 and 3 are near-identical, so no follow-through.; REDO: Frame 1's debris sits only 6px from frame 2. Frame 4 copies frame 1 (club raised) instead of recovering. Topknot is missing in frames 1 and 4. |
| enf_balvan_death | ACCEPT | Topples forward left into a plank heap on the ground line, 6 frames; eyes still glow in last frames, and the figure is much smaller than other sheets. |  |
| enf_thrower_idle | ACCEPT | Good 4-frame loop facing left, consistent ground; eyes are pure #FF00FF and will key out unless keyed by edge flood-fill or recoloured. |  |
| enf_thrower_move | ACCEPT | Shambling 6-frame walk left, feet alternate, consistent scale; gaps about 50 px (a little tight), same magenta-eye keying risk. |  |
| enf_thrower_windup | ACCEPT | 3 frames ending in a fully cocked claw, clear silhouette, faces left; magenta eyes need care when keying. |  |
| enf_thrower_attack | ACCEPT | Clear left claw rake in frame 2, on model with idle. Small pinkish smear between the arm and hip in frame 3; clean it up. | REDO: Frames 2 and 3 are only 8 px apart; the full claw reach lands on frame 3 instead of 2; magenta spill near the hip in frames 1 and 4. |
| enf_kikimora_intro | ACCEPT | 8 frames, clean rise and ground line. Small note: frame 1 shows the head and eye, not just the headband feathers. |  |
| bf_yaga_idle | ACCEPT | 6 frames, feet stay planted, on style. She leans on the pestle, not the bone staff. Gaps are tight; check they reach 80px at full size. |  |
| bf_yaga_move | REDO | Front foot stays planted and legs never alternate; frames nearly identical, so she will slide. Not leaning on staff; boots/hem differ from idle. | REDO: Off-model: purple sarafan and light embroidered blouse don't match the other Yaga sheets. Magenta shows through the legs in frames 3 and 6. |
| bf_yaga_pestle | ACCEPT | Slam lands on the left with dust and recovers. Frame 1 starts with the pestle low, which jumps from the overhead end of the wind-up. |  |
| bf_yaga_pestle_w | ACCEPT | Clean build-up to a full overhead raise with both arms. Pinkish kerchief and white sleeves drift off-model; the kerchief is near magenta, so check keying. |  |
| enf_kikimora_hurt | ACCEPT | 2 frames, faces left, clear recoil and pained face, design matches the other Kikimora sheets. |  |
| enf_kikimora_death | ACCEPT | 8 frames: staggers, drops spindle, kneels, ends as a moss heap on the ground line. Gaps between frames 1-4 are tight. |  |
| bf_yaga_brew_w | ACCEPT | Clear sequence: pestle stowed, reaches into sarafan, vial out and raised; two hands only, good gaps. Small costume drift versus idle (patches/hem). | REDO: Frame 3 has a third hand at her chest with magenta bleeding through. She never puts the pestle away. |
| bf_yaga_brew | ACCEPT | Vial leaves her hand in frames 2-3, faces left, consistent scale and ground line, on style. |  |
| bf_yaga_crows_w | ACCEPT | Arms and staff raised, screeching, crows appear in frames 3-4. Frame 1 hem trim and pose differ slightly; minor. |  |
| bf_yaga_jump_in | ACCEPT | 6 frames rising with legs tucked, allowed to leave the ground line. The dress is reddish-brown with an embroidered apron, off-model but minor in a fast jump. |  |
