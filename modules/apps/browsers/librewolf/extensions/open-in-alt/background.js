// An extension can't exec anything, so the actual `librewolf -P alt` happens in
// a native messaging host; the default.nix beside this ships it under this
// name.
const HOST = "open_in_alt";

// This is an event page, so it gets torn down and re-run, but the menu item
// outlives it. Swallow the duplicate-ID error instead of tracking installs.
browser.menus.create({
  id: "open-in-alt",
  title: "Open Link in Alt Profile",
  contexts: ["link"],
  // The other profile has no use for a mailto: or javascript: link.
  targetUrlPatterns: ["*://*/*", "file:///*"],
}, () => void browser.runtime.lastError);

browser.menus.onClicked.addListener(info => {
  if (info.menuItemId !== "open-in-alt") return;
  browser.runtime
    .sendNativeMessage(HOST, {
      url: info.linkUrl,
      window: info.modifiers.includes("Shift"),
    })
    .catch(e => console.error(`${HOST}: ${e.message}`));
});
