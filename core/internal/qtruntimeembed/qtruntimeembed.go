package qtruntimeembed

import "github.com/duxlabs-dev/dux-go/qtruntime"

// Locator extracts the runtime a withqtruntime build carries; "" otherwise.
var Locator = qtruntime.Embedded(libFS, "lib", "dux-edit")
