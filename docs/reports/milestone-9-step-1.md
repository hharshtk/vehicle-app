# Milestone 9, step 1: the 3D hatchback

24 December 2026, branch `garage-3d`. Pictures are in [milestone-9-step-1/](milestone-9-step-1/); start with [every angle and paint](milestone-9-step-1/angles-and-paints.png).

**Result:** the hatchback is on the iPhone and ready for review. The other six body types have not been started.

## Built

- **The car.** A hatchback built in Swift with doors, glass, lamps, mirrors, five-spoke wheels and a soft shadow. No downloaded model, logo or real car shape. It takes the vehicle's paint colour.
- **Touch.** Drag to turn, pinch to zoom, double tap to reset. The camera cannot go under the floor or into the body. The wheels turn when the car rolls in.
- **Number plate.** Front and rear, from the vehicle's registration. Add or change it with the button under the car or by tapping the plate. It is blank when there is none. Long text shrinks or takes two lines, and other scripts work.
- **Accessibility.** VoiceOver has a description of the car and its view, and can turn it. Two buttons turn it without dragging. With Reduce Motion it does not roll or glide.
- **Battery.** It draws only while something moves, and stops at rest, under a sheet and in the background.
- **Later models.** A `Car_<bodytype>.usdz` file with the agreed part names replaces a built car by itself.

The car is on the Garage and vehicle screens. Other body types keep their drawing.

## Tested

| Check | Result |
| --- | --- |
| Mac tests | 215 pass, 30 of them for the new package |
| Simulator tests | 67 pass, including real drags, pinches, double taps and typing a plate |
| Release build | No compiler warnings, only Xcode's known notice about Siri actions |
| Screens | Light, dark and the largest text size, looked at on an iPhone 18 Pro simulator |
| Size | Under 60,000 triangles |
| Time until the car shows, on the simulator | About 3.2 s the first time after a new install, about 0.4 s after that |

After the last full run I changed the row of buttons under the car for large text. I then reran the view model, touch target and 3D touch tests, not the other screen tests.

## Not tested

- On the iPhone: frame rate, warmth, battery and how dragging feels. Only installing and opening were checked.
- VoiceOver by ear, right-to-left layout, and iOS 26.
- A real USDZ file. Loading was tested with a model saved by the app's own code.

One screenshot out of many showed an empty screen just after launch, on a simulator that had just finished a build. Four more launches were fine, and I did not find the cause.

## Different from the brief

- **`RealityRenderer` instead of `RealityView`.** Both are RealityKit, but `RealityView` cannot be paused.
- **No automatic return** to the first view after 3 seconds. Double tap does it.
- **Low Power Mode:** drag and pinch are off, and the two buttons turn the car in steps.
- **No floor reflection,** only a shadow.
- **Dust** does not show on the 3D car until step 3.
- **While the model loads,** the stage is empty for up to 0.6 s, then the drawing takes its place until the car is ready.

## For you to decide

1. Is the shape right? The other body types will follow its style.
2. Should the plate be hidden in the iOS app switcher? It can be seen there now.
