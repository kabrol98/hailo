# Shearjaw · the braking stance

The first read from the player’s height should be two jade shoulder blades pitched up behind a low wedge of skull. A sliver of daylight separates each cheek from the forearm. Two long upper shears bracket a short lower hook. The Spitter sits in the trough between the blades, with only the bore breaking the outline from the front. Keep it dark until the shot cue.

## Where the weight goes

Use the slope of a spotted hyena’s back and the deep front of its rib cage. Hang that chest between mobile shoulder blades. Tuck the belly up sharply before the pelvis. Give the hind legs the folded profile of a stalking leopard, with the kneecap ahead of the hip, the heel high behind it and a long lever down to the toes. Keep the existing Stalker targets of 1.25 m height, 0.40 m capsule radius and 0.85 m head centre. The outer blades and fingertips are visual extensions.

Borrow a gorilla’s knuckle support for the hands. Two thick middle rays take the stop on bent fingers. The shorter outside ray spreads for lateral stability. The thumb hooks inward, clear of the floor. The wrist sits behind the contact patch so the forearm can roll over it as the chest comes through.

Use a crocodilian brow as a roof over three recessed eyes per side. The foremost pair sights down the snout. The rear pairs watch laterally. The jaw joint sits behind the eyes. The mandible closes inside the upper shears like a pair of secateurs. Leave a wedge of flexible cheek at the hinge. In the sculpt, seat the teeth in raised gum sockets, fold the upper lids under the brow, and carry the compressed cheek folds into a loose throat that stretches on the gape.

## Motion targets

- **Idle** — Ribs widen behind the elbows. The nose samples first, then the neck follows. Let one set of lids close just before the other.
- **Run** — Roll each shoulder past the planted wrist. Hind feet collect under the abdomen before the back extends. Keep the brow level through the stride.
- **Gather** — Kill the bore light. Catch the last stride on one hand, fold both heels under the pelvis and draw the hands back. The plates tip forward as the scapulae slide.
- **Leap** — Uncoil hips, knees and ankles in that order. Keep the elbows tucked until the last reach. Land palm first and let the rib cage drop between the shoulders.
- **Claw** — Brace on the opposite hand. Turn the sternum before extending the wrist. Open the digits on the reach and curl through contact.
- **Hit** — Local recoil at the struck mass, then a corrective step. Keep the supporting wrist planted.
- **Death** — Lose one elbow, strike the ground with the plate, then let the pelvis and loose lower jaw settle at different times.

## From blockout to game

The [blockout](blockout.py) is a proportion study. To regenerate its stills and editable maquette, run `blender -b --factory-startup --python-exit-code 1 -P docs/art/shearjaw/study/blockout.py` from the project root with the render lock held. The files go to `build/shearjaw-study/`.

The [production build](../README.md#rebuild) uses the existing 64-joint skeleton. It keeps two long fingers and an opposing thumb per hand. The dark pads sit on the first knuckles so the claws can fold under without dragging the pads along. The run and gather keep the hands clear of the terrain for the existing two-foot gait. The right palm takes weight on landing. The reach starts two chart frames later, leaving less time between full extension and the catch.

The upper tusks curve back under the cheeks. The snout tips up during the collapse to clear the longer tips. The shorter lower shoulder blade follows its larger neighbour on the same moving joint. Both roots sit outboard of the brow to leave room for the head to turn.
