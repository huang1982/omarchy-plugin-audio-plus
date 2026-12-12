// Port colors by direction, shared by PortHandle and PortGroupHandle.
// Hardcoded, not theme tokens: Color.accent can equal Color.foreground
// depending on the theme, which made both directions look identical.

function forDirection(direction) {
  return direction === "output" ? "#4caf50" : "#4a90e2"
}
