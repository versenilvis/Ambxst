pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.modules.theme
import qs.modules.design as UI
import qs.modules.components

Rectangle {
    id: root
    color: "transparent"
    implicitWidth: 400
    implicitHeight: 300
    readonly property alias searchHost: searchSlot
    property int currentSection: 0
    property int selectedIndex: 0
    property string searchQuery: ""
    signal searchFocusRequested()

    function selectResult(index: int) {
        const result = filteredSections[index];
        if (!result) return;
        selectedIndex = index;
        currentSection = result.section;
        dispatchSubSection(result.section, result.subSection);
    }

    function selectNext() { selectResult(selectedIndex + 1); }
    function selectPrevious() { selectResult(selectedIndex - 1); }
    function activateCurrent() { selectResult(selectedIndex); }

    onFilteredSectionsChanged: {
        if (!filteredSections.length) selectedIndex = -1;
        else selectResult(searchQuery ? 0 : currentSection);
    }

    SettingsIndex { id: searchIndex }

    function dispatchSubSection(sectionId, subSectionId) {
        if (!subSectionId || subSectionId === "") return;
        
        if (sectionId === 4) themePanel.currentSection = subSectionId;
        if (sectionId === 6) systemPanel.currentSection = subSectionId;
        if (sectionId === 7) compositorPanel.currentSection = subSectionId;
        if (sectionId === 8) shellPanel.currentSection = subSectionId;
    }

    // Fuzzy match: checks if all characters of query appear in order in target
    function fuzzyMatch(query, target) {
        if (query.length === 0) return true;
        if (target.length === 0) return false;
        const lowerQuery = query.toLowerCase();
        const lowerTarget = target.toLowerCase();
        let queryIndex = 0;
        for (let i = 0; i < lowerTarget.length && queryIndex < lowerQuery.length; i++) {
            if (lowerTarget[i] === lowerQuery[queryIndex]) {
                queryIndex++;
            }
        }
        return queryIndex === lowerQuery.length;
    }

    // Score a fuzzy match (higher is better)
    function fuzzyScore(query, target) {
        if (query.length === 0) return 0;
        if (target.length === 0) return -1;
        const lowerQuery = query.toLowerCase();
        const lowerTarget = target.toLowerCase();

        // Exact match gets highest score
        if (lowerTarget.includes(lowerQuery)) return 1000 + (100 - target.length);

        // Fuzzy scoring
        let queryIndex = 0, score = 0, consecutive = 0, maxConsecutive = 0;
        for (let i = 0; i < lowerTarget.length && queryIndex < lowerQuery.length; i++) {
            if (lowerTarget[i] === lowerQuery[queryIndex]) {
                queryIndex++;
                consecutive++;
                maxConsecutive = Math.max(maxConsecutive, consecutive);
                if (i === 0 || " -_".includes(lowerTarget[i - 1])) score += 10;
            } else {
                consecutive = 0;
            }
        }
        return queryIndex === lowerQuery.length ? score + maxConsecutive * 5 : -1;
    }

    // Original sections model
    readonly property var sectionModel: [
        { icon: Icons.wifiHigh, label: "Network", section: 0, isIcon: true },
        { icon: Icons.bluetooth, label: "Bluetooth", section: 1, isIcon: true },
        { icon: Icons.faders, label: "Mixer", section: 2, isIcon: true },
        { icon: Icons.waveform, label: "Effects", section: 3, isIcon: true },
        { icon: Icons.paintBrush, label: "Theme", section: 4, isIcon: true },
        { icon: Icons.keyboard, label: "Binds", section: 5, isIcon: true },
        { icon: Icons.circuitry, label: "System", section: 6, isIcon: true },
        { icon: Icons.compositor, label: "Compositor", section: 7, isIcon: true },
        { icon: Qt.resolvedUrl("../../../../assets/ambxst/ambxst-icon.svg"), label: "Ambxst", section: 8, isIcon: false }
    ]

    // Filtered sections based on search query
    readonly property var filteredSections: {
        if (searchQuery.length === 0) return sectionModel;
        
        const query = searchQuery.toLowerCase();
        return searchIndex.items.filter(item => {
             return fuzzyMatch(query, item.label) || (item.keywords && item.keywords.includes(query));
        }).map(item => ({ 
            label: item.label,
            section: item.section,
            subSection: item.subSection || "",
            subLabel: item.subLabel || "",
            icon: item.icon,
            isIcon: item.isIcon !== undefined ? item.isIcon : true,
            score: fuzzyScore(query, item.label) 
        })).sort((a, b) => b.score - a.score);
    }

    RowLayout {
        anchors.fill: parent
        spacing: UI.Design.inset * 2

        ColumnLayout {
            Layout.preferredWidth: Math.max(198, Math.min(220, root.width * 0.22))
            Layout.maximumWidth: Layout.preferredWidth
            Layout.minimumWidth: Layout.preferredWidth
            Layout.fillHeight: true
            spacing: UI.Design.inset

            UI.UiLabel {
                Layout.preferredHeight: UI.Design.controlHeight
                verticalAlignment: Text.AlignVCenter
                text: "Settings"
                font.pixelSize: UI.Design.bodySize + 10
                font.weight: Font.Bold
            }
            Item {
                id: searchSlot
                Layout.fillWidth: true
                Layout.preferredHeight: 40
            }

            ListView {
                id: sidebar
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                UI.MenuWheel { view: sidebar }
                model: root.filteredSections
                currentIndex: root.selectedIndex
                keyNavigationEnabled: false
                spacing: 4
                highlightMoveDuration: UI.Design.slideMs
                highlightResizeDuration: UI.Design.feedbackMs
                highlightMoveVelocity: -1
                highlightResizeVelocity: -1
                highlight: StyledRect {
                    radius: UI.Design.rowRadius
                    variant: "focus"
                }

                delegate: AbstractButton {
                    id: entry
                    required property int index
                    required property var modelData
                    readonly property bool selected: index === root.selectedIndex
                    readonly property color foreground: selected ? UI.Design.accent : UI.Design.ink
                    width: sidebar.width
                    height: Math.max(UI.Design.controlHeight + 4, contentItem.implicitHeight + 10)
                    leftPadding: 10
                    rightPadding: 10
                    hoverEnabled: true
                    Accessible.name: modelData.label
                    Accessible.selected: selected
                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                    background: Rectangle {
                        radius: UI.Design.rowRadius
                        color: Qt.alpha(UI.Design.ink, entry.down ? 0.13 : entry.hovered ? 0.07 : 0)
                        border.color: entry.visualFocus ? UI.Design.accent : "transparent"
                        Behavior on color {
                            ColorAnimation { duration: entry.down ? 0 : UI.Design.feedbackMs }
                        }
                    }
                    contentItem: RowLayout {
                        spacing: UI.Design.gap + 2
                        Item {
                            implicitWidth: 20
                            implicitHeight: 20
                            UI.Glyph {
                                anchors.centerIn: parent
                                visible: entry.modelData.isIcon
                                text: entry.modelData.isIcon ? entry.modelData.icon : ""
                                size: 18
                                color: entry.foreground
                            }
                            SvgIcon {
                                anchors.centerIn: parent
                                visible: !entry.modelData.isIcon
                                source: visible ? entry.modelData.icon : ""
                                color: entry.foreground
                                size: 18
                            }
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2
                            UI.UiLabel {
                                Layout.fillWidth: true
                                text: entry.modelData.label
                                color: entry.foreground
                                font.weight: entry.selected ? Font.Bold : Font.Normal
                            }
                            UI.UiLabel {
                                Layout.fillWidth: true
                                visible: !!entry.modelData.subLabel
                                text: entry.modelData.subLabel || ""
                                color: UI.Design.secondary
                                font.pixelSize: UI.Design.bodySize - 2
                                font.weight: Font.Normal
                            }
                        }
                    }
                    onClicked: {
                        root.selectResult(index);
                        root.searchFocusRequested();
                    }
                }
            }
        }

        Rectangle {
            Layout.preferredWidth: 1
            Layout.fillHeight: true
            color: Qt.alpha(UI.Design.ink, 0.1)
        }

        StackLayout {
            id: contentArea
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            readonly property int maxContentWidth: 580
            currentIndex: root.filteredSections.length ? root.currentSection : emptyResult.StackLayout.index

            WifiPanel { maxContentWidth: contentArea.maxContentWidth }
            BluetoothPanel { maxContentWidth: contentArea.maxContentWidth }
            AudioMixerPanel { maxContentWidth: contentArea.maxContentWidth }
            EasyEffectsPanel { maxContentWidth: contentArea.maxContentWidth }
            ThemePanel { id: themePanel; maxContentWidth: contentArea.maxContentWidth }
            BindsPanel { maxContentWidth: contentArea.maxContentWidth }
            SystemPanel { id: systemPanel; maxContentWidth: contentArea.maxContentWidth }
            CompositorPanel { id: compositorPanel; maxContentWidth: contentArea.maxContentWidth }
            ShellPanel { id: shellPanel; maxContentWidth: contentArea.maxContentWidth }
            Item {
                id: emptyResult
                UI.UiLabel {
                    anchors.centerIn: parent
                    text: "No matching settings"
                    color: UI.Design.secondary
                }
            }
        }
    }
}
