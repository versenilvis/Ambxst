pragma ComponentBehavior: Bound

import QtQuick
import qs.modules.notch
import qs.modules.services
import qs.modules.theme

ActivityBubble {
    glyph: Icons.drop
    accent: HydrationService.alertActive ? Colors.yellow : Colors.cyan
    progress: HydrationService.goalProgress
    hint: HydrationService.alertActive ? "Time to drink" : "Hydration"
    onClicked: Visibilities.openShelf("hydration", Screen.name)
}
