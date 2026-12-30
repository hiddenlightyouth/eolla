# Accessibility

Eolla should be usable by everyone, including people who use VoiceOver, Voice Control or other accessibility settings on the Mac. This page describes what the app supports today and how to tell us when something doesn't work.

Last reviewed: November 16, 2026, on a real Mac with VoiceOver and Voice Control. Updated November 18, 2026 for version 1.0, which has no shop and adds the Egg Odds screen. Updated December 27, 2026 for version 2.0, where the home window became a village.

## Supported Features

These match the Accessibility Nutrition Labels on the App Store. "Common tasks" means getting your first egg and naming it, hatching it, giving snacks and water, hiding and showing the pet, changing settings, browsing the collection, and checking the egg odds.

| Feature | Supported | Notes |
| --- | :---: | --- |
| VoiceOver | Yes | Every common task can be done with VoiceOver from start to finish |
| Voice Control | Yes | Every action is a named button. Nothing requires dragging or rubbing |
| Dark Interface | Yes | The app window is always dark |
| Differentiate Without Color Alone | Yes | Gauges are rows of ten carrots and ten water drops. You can read them by shape and count, empty ones are much darker, and pointing at a row shows the percentage. States are also shown with text or symbols. In the collection, coats you have met are filled dots and the rest are empty outlines |
| Sufficient Contrast | Yes | All text meets at least 4.5:1 against the background |
| Reduced Motion | Yes | Follows the system setting and the app's own Reduce Motion setting |
| Captions | Not applicable | The app has no video or spoken audio |
| Audio Descriptions | Not applicable | The app has no video |

## VoiceOver

1. The village in the home window and the pet on your desktop are each read as a single button named after your pet. The hint tells you what happens when you press it, such as waking the egg or saying hi. Your other pets walk around the village as scenery, and each of them is read as a card in My Pets. The camera in the square is read as a "Group Photo" button, and the village itself has a "Group Photo" action for when the camera is out of view. "Everyone is here" is announced once all your pets have gathered, and pressing the same button again lets them go.
2. The desktop pet has named actions: say hi (or wake up for an egg) and hide for a while.
3. When your pet is hungry or thirsty, the thought bubble is read as text, for example "I'm hungry, snack please."
4. Fullness and water gauges are read as a name and a percentage. The status under the pet's name is read as "Status" followed by each word shown, such as "Sleepy, Hungry".
5. Collection cards read the coats you have collected, for example "Coats 2/3" and the coat names.
6. When a grown pet can pick up a new egg, the card's title, description and Pick Up button are read separately.
7. When a new version is on the App Store, the update button is read as "Update to Version" and the version number.
8. Moments you might miss without looking, like hatching or growing up, are announced.
9. The pet's name, onboarding titles and settings sections are headings, so you can jump between them with the rotor.
10. On the Egg Odds screen, each section title is a heading and each row is read at once as name, description and chance. "Odds by breed" and "Odds by color" are buttons whose value is expanded or collapsed. The small color dots are hidden.
11. Shop buttons are read as the breed name and the price, not only the price. The shop is not in version 1.0 and is planned for 1.1.
12. The menu bar icon describes the pet's current state. The menu bar menu is a standard macOS menu.
13. Decorations such as stage dots, speech bubbles and fireworks are hidden from VoiceOver.

## Voice Control

1. Every button has a visible name you can say. When the shop is available, its buttons can be called by price or by breed name.
2. Settings toggles can be called by their row titles even though the label is visually hidden.
3. "Show numbers" puts a number on every button in the home window and Settings (and the shop, when it is available).

## Things You Can Do Without a Mouse

Some interactions use the mouse, but each has another way:

| Mouse interaction | Alternative |
| --- | --- |
| Drag the pet to move it | "Bring Back" in Settings ("I can't find my pet") returns it to the bottom-right corner of the current screen |
| Right-click for snack, water or hide | Buttons in the home window and the menu bar, and the desktop pet's VoiceOver actions |
| Rub to pet | Petting is just for fun and is not needed for any task |
| Drag to look around the village | Press Q or E, and the view turns left or right |
| Right-click another pet in the village to switch to it | Choose its card in My Pets |

Walking around the village uses W, A, S, D or the arrow keys. It is just for fun too, and so is the group photo: every task can be done with the buttons.

## Contrast and Transparency

1. Text uses three colors with contrast ratios of about 15:1, 9:1 and 7:1 against the app background. Over the bright village, text is white with a dark outline, and pet names and buttons are dark text on white, and all of them keep at least 4.5:1. The name of a pet hidden behind a house or a tree sits on a fainter plate but stays above 4.5:1. With Reduce Transparency or Increase Contrast on, the text sits on solid dark panels, and the names and the buttons turn solid with dark borders.
2. Screens such as Settings open on a solid dark panel in front of the village, so text never sits on a moving background. The first-launch screens let the desktop show through. If you turn on Reduce Transparency or Increase Contrast in System Settings, they become solid.

## Motion

When Reduce Motion is on (in System Settings or in the app's Settings), the desktop pet stops wandering, the village stands still until you walk or look around, pets appear in place for a group photo instead of running there, outfits change right away without the puff of cloud, animations pause or become simple fades, and the purchase fireworks are skipped.

## Known Limitations

1. The pet on the desktop floats in a transparent panel, so it can be harder to find with VoiceOver than the home window. Everything it does is also available from the menu bar.

## Feedback

If something is hard to use, or a part of the app doesn't work with your assistive technology, please [open an issue](https://github.com/hiddenlightyouth/eolla/issues/new/choose) and tell us what you were trying to do, what you're using (for example VoiceOver or Voice Control) and your macOS version.

For developers: the rules for keeping new screens accessible are in [docs/accessibility.md](../docs/accessibility.md) (Korean).
