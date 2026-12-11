// SPDX-License-Identifier: GPL-3.0-only

import QtQuick
import QtWayland.Compositor
import QtWayland.Compositor.XdgShell

import QtQuick.Window
import QtQml.Models

import de.EmbeddedCompositor.dbus
import de.EmbeddedCompositor.embeddedshell
import de.EmbeddedCompositor.configuration

import "DefaultTaskSwitcher"
import "Notifications"

WaylandCompositor {
    objectName: "compositor"

    TextInputManager {}

    XdgOutputManagerV1 {
        WaylandOutput {
            id: waylandOutput

            objectName: "output"

            transform: {
                if (rootTransformItem.state === "90") {
                    return WaylandOutput.Transform90
                } else if (rootTransformItem.state === "180") {
                    return WaylandOutput.Transform180
                } else if (rootTransformItem.state === "270") {
                    return WaylandOutput.Transform270
                } else {
                    return WaylandOutput.TransformNormal
                }
            }

            physicalSize: Qt.size(configuration.screenPhysicalWidth,configuration.screenPhysicalHeight)
            manufacturer: "JUMO"
            model: "variTron"

            window: window

            XdgOutputV1 {
                id: xdgOutput

                name: "main screen"
                logicalPosition: waylandOutput.position
                logicalSize: {
                    if (waylandOutput.transform == WaylandOutput.Transform90 || waylandOutput.transform == WaylandOutput.Transform270) {
                        return Qt.size(window.height,window.width)
                    } else {
                        return Qt.size(window.width,window.height)
                    }
                }
            }
        }
    }

    Window {
        id: window

        objectName: "compositorWindow"

        // the window tracks the physical screen dimensions
        width: configuration.screenWidth
        height: configuration.screenHeight

        color: configuration.backgroundColor
        visible: true

        RootTransformer {
            id: rootTransformItem

            state: dbusScreenInterface.orientation
            fullScreen: dbusScreenInterface.fullScreen

            property Item activeArea

            Item {
                Keys.onPressed: (event)=> {
                    if (event.key === Qt.Key_Super_L || event.key === Qt.Key_Super_R) {
                        if (taskSwitcherLoader.item.state === "open") {
                            taskSwitcherLoader.item.close()
                        } else {
                            taskSwitcherLoader.item.open()
                        }
                    } else if (event.key === Qt.Key_F1) {
                        rootTransformItem.state = "0"
                    } else if (event.key === Qt.Key_F2) {
                        rootTransformItem.state = "90"
                    } else if (event.key === Qt.Key_F3) {
                        rootTransformItem.state = "180"
                    } else if (event.key === Qt.Key_F4) {
                        rootTransformItem.state = "270"
                    } else {
                        screenSaverController.reset()
                    }
                }

                focus: true
            }

            Item {
                id: centerArea

                property Item currentShellSurfaceItem
                readonly property string currentShellSurfaceItemUuid: currentShellSurfaceItem?.uuid ?? ""

                function selectSurface(shellSurface, view) {
                    for (var i = 0; i < children.length; i++) {
                        var shellSurfaceItem = children[i]
                        if (shellSurfaceItem.shellSurface === shellSurface) {
                            shellSurfaceItem.currentView = view
                            currentShellSurfaceItem = shellSurfaceItem
                            return
                        }
                    }

                    console.warn("Could not find the ShellSurfaceItem for", shellSurface, view)
                }

                objectName: "centerArea"

                anchors.top: !rootTransformItem.fullScreen ? topArea.bottom : rootTransformItem.top
                anchors.left: !rootTransformItem.fullScreen ? leftArea.right : rootTransformItem.left
                anchors.right: !rootTransformItem.fullScreen ? rightArea.left : rootTransformItem.right
                anchors.bottom: !rootTransformItem.fullScreen ? bottomArea.top : rootTransformItem.bottom

                transform: Translate {
                    y: keyboardLoader.contentYTranslate
                }

                onCurrentShellSurfaceItemChanged: {
                    if (currentShellSurfaceItem == null) {
                        if (centerApplicationViewModel.count > 0) {
                            var entry = centerApplicationViewModel.get(0)
                            console.log("selectSurface called due to shell surface item destruction fallback to", entry.data.surface, entry.data.view)
                            selectSurface(entry.data.surface, entry.data.view)
                        } else {
                            console.log("last surface closed...")
                        }
                    }
                }

                onCurrentShellSurfaceItemUuidChanged: {
                    taskSwitcherInterface.currentView = currentShellSurfaceItemUuid
                }
            }

            Item {
                id: leftArea

                property Item currentShellSurfaceItem

                objectName: "leftArea"

                z: rootTransformItem.activeArea === leftArea ? 1 : 0

                width: currentShellSurfaceItem?.margin ?? 0
                anchors.bottom: bottomArea.top
                anchors.left: parent.left
                anchors.top: topArea.bottom
                visible: !rootTransformItem.fullScreen
            }

            Item {
                id: rightArea

                property Item currentShellSurfaceItem

                objectName: "rightArea"

                z: rootTransformItem.activeArea === rightArea ? 1 : 0

                width: currentShellSurfaceItem?.margin ?? 0
                anchors.bottom:bottomArea.top
                anchors.right: parent.right
                anchors.top: topArea.bottom
                visible: !rootTransformItem.fullScreen
            }

            Item {
                id: topArea

                property Item currentShellSurfaceItem

                objectName: "topArea"

                z: rootTransformItem.activeArea === topArea ? 1 : 0

                height: currentShellSurfaceItem?.margin ?? 0
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                visible: !rootTransformItem.fullScreen
            }

            Item {
                id: bottomArea

                property Item currentShellSurfaceItem

                objectName: "bottomArea"

                z: rootTransformItem.activeArea === bottomArea ? 1 : 0

                height: currentShellSurfaceItem?.margin ?? 0
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                visible: !rootTransformItem.fullScreen
            }

            Loader {
                id: taskSwitcherLoader

                function doSwitch(shellSurface, view) {
                    console.log("selectSurface called due to task switcher loader activation of", shellSurface, view)
                    centerArea.selectSurface(shellSurface, view)
                }

                z: 2

                anchors.fill:parent
                source: configuration.taskSwitcherUrl
                active: true

                onLoaded: {
                    item.surfaceModel = centerApplicationViewModel
                    item.switchTask.connect(doSwitch)
                }
            }

            Loader {
                id: keyboardLoader

                readonly property int contentYTranslate: item ? item.contentYTranslate : 0

                z: 2

                source: "Keyboard.qml"
                anchors.fill: parent

                onStatusChanged: {
                    if (status === Loader.Error) {
                        console.warn("Failed to load virtual keyboard:", sourceComponent.errorString())
                    }
                }
            }

            Notifications {
                z: 2

                anchors.fill: parent
            }

            Loader {
                id: globalOverlayLoader

                z: 2

                anchors.fill:parent
                source: configuration.globalOverlayUrl
                active: true
            }

            ScreenSaverController {
                id: screenSaverController

                z: 2

                timeoutSeconds: dbusScreenInterface.screenSaverTimeoutSeconds
                screenSaverUrl: configuration.screenSaverUrl
                screenSaverEnabled: dbusScreenInterface.screenSaverEnabled
                mouseHoverSupport: configuration.screenSaverMouseHoverSupport
            }
        }

        Item {
            id: limboArea
            objectName: "limboArea"
            visible: false
        }
    }

    property var anchorMap: ({
         [EmbeddedShellTypes.Top]: topArea,
         [EmbeddedShellTypes.Bottom]: bottomArea,
         [EmbeddedShellTypes.Left]: leftArea,
         [EmbeddedShellTypes.Right]: rightArea,
         [EmbeddedShellTypes.Center]: centerArea,
         [EmbeddedShellTypes.Undefined]: limboArea,
    })

    ListModel {
        id: centerApplicationViewModel

        property var surfaces: ({})

        function addSurface(shellSurface, shellSurfaceItem) {
            if (surfaces.hasOwnProperty(shellSurface)) {
                console.debug("application model: duplicate key!", shellSurface.uuid)
                return
            }

            surfaces[shellSurface] = {
                views: []
            }

            append({data: {view: null, surface: shellSurface}})
            shellSurfaceItem.surfaceDestroyed.connect(function() {
                removeSurface(shellSurface)
            })

            shellSurface.anchorChanged.connect(function() {
                if (shellSurface.anchor !== EmbeddedShellTypes.Center) {
                    removeSurface(shellSurface)
                }
            });
        }

        function removeSurface(shellSurface) {
            for (var i = count - 1; i >= 0; --i) {
                if (get(i).data.surface === shellSurface) {
                    remove(i)
                }
            }
            delete surfaces[shellSurface]
        }

        function createView(shellSurface, view) {
            console.log("compositor: create view", view, "for surface", shellSurface)
            var entry = surfaces[shellSurface]

            view.aboutToBeSelected.connect(function() {
                if (!centerArea.currentShellSurfaceItem || centerArea.currentShellSurfaceItem.currentView !== view) {
                    console.log("selectSurface called due to view", view, "aboutToBeSelected.", view.uuid, centerArea.currentShellSurfaceItem?.uuid)
                    centerArea.selectSurface(shellSurface, view)
                }
            })

            view.aboutToBeDestroyed.connect(function() {
                for (var i = count - 1; i >= 0; --i) {
                    var data = get(i).data
                    if (data.view === view) {
                        var surface = data.surface
                        remove(i)

                        if (!findByUuid(data.surface.uuid)) {
                            append({data: {view: null, surface: shellSurface}})
                        }

                        // Fall back to uuid of surface
                        if (centerArea.currentShellSurfaceItem?.currentView === view) {
                            console.log("selectSurface called due to view", view, "aboutToBeDestroyed. Falling back to uuid", data.surface.uuid, "of surface")
                            centerArea.selectSurface(shellSurface, null)
                        }

                        var entry = surfaces[shellSurface]
                        var index = entry.views.indexOf(view)
                        if (index >= 0) {
                            entry.views.splice(index, 1)
                        }

                        return
                    }
                }

                console.warn("view", view, "not found in view model!")
            });

            append({data: {view: view, surface: shellSurface}})

            if (entry.views.length === 0) {
                entry.views.push(view)

                // Remove the surface entry without a view that was created during surface creation
                for (var i = 0; i < count; i++) {
                    var data = get(i).data
                    if (data.surface === shellSurface && !data.view) {
                        remove(i)
                        break
                    }
                }

                if (!centerArea.currentShellSurfaceItem || centerArea.currentShellSurfaceItem.shellSurface === shellSurface) {
                    console.log("selectSurface called due to first view being created", shellSurface, view)
                    centerArea.selectSurface(shellSurface, view)
                }
            }
        }

        function findByUuid(uuid) {
            for (var i = 0; i < count; i++) {
                var entry = get(i).data
                if (entry.surface.uuid === uuid || entry.view !== null && entry.view.uuid === uuid) {
                    return entry
                }
            }
        }
    }

    Component {
        id: shellSurfaceItemComponent

        ShellSurfaceItem {
            id: shellSurfaceItem

            property bool isCurrentSurface: parent.currentShellSurfaceItem === shellSurfaceItem
            visible: isCurrentSurface

            onActiveFocusChanged: {
                if (activeFocus) {
                    rootTransformItem.activeArea = parent
                } else if (rootTransformItem.activeArea === parent) {
                    rootTransformItem.activeArea = null
                }
            }

            onSurfaceDestroyed:  destroy()
            onWidthChanged: Qt.callLater(handleResized)
            onHeightChanged: Qt.callLater(handleResized)

            Component.onCompleted: {
                handleAnchor()
                updateVisibility()
            }

            property int margin: shellSurface.margin
            property string uuid: currentView ? currentView.uuid : shellSurface.uuid
            property var currentView: null

            onCurrentViewChanged: {
                if (currentView != null) {
                    currentView.select()
                }
            }

            onIsCurrentSurfaceChanged: {
                updateVisibility()
            }

            Connections {
                target: shellSurface
                function onAnchorChanged() {
                    handleAnchor()
                }

                function onSizeChanged(size) {
                    Qt.callLater(handleResized)
                }

                function onCreateView(view) {
                    centerApplicationViewModel.createView(shellSurface, view)
                }

                function onActivate() {
                    shellSurfaceItem.forceActiveFocus()
                }
            }

            function updateVisibility() {
                if (shellSurface) {
                    shellSurface.sendVisibleChanged(isCurrentSurface)
                }
            }

            function handleAnchor() {
                var targetArea = anchorMap[shellSurface.anchor]

                if (shellSurface.anchor === EmbeddedShellTypes.Center) {
                    centerApplicationViewModel.addSurface(shellSurface, shellSurfaceItem)
                } else if (shellSurface.anchor === EmbeddedShellTypes.Undefined) {
                    shellSurfaceItem.parent = limboArea
                    console.log("undefined -> noop")
                    return
                }

                shellSurfaceItem.parent = targetArea
                shellSurfaceItem.anchors.left = targetArea !== rightArea ? targetArea.left : undefined
                shellSurfaceItem.anchors.right = targetArea !== leftArea ? targetArea.right : undefined
                shellSurfaceItem.anchors.top = targetArea !== bottomArea ? targetArea.top : undefined
                shellSurfaceItem.anchors.bottom = targetArea !== topArea ? targetArea.bottom : undefined

                if (shellSurface.anchor !== EmbeddedShellTypes.Undefined
                        && shellSurface.anchor !== EmbeddedShellTypes.Center) {
                    // Note: Center area surface selection is done via TaskSwitcher and not automatically
                    targetArea.currentShellSurfaceItem = shellSurfaceItem
                }
            }

            function handleResized() {
                let newWidth = width
                let newHeight = height

                // Only resize the side that is anchored, the other is taken from the client,
                // otherwise there can be a race between the client changing its requested size
                // and the compositor applying one, particularly when it comes to screen rotation.

                const targetArea = anchorMap[shellSurface.anchor]
                if (targetArea) {
                    if (targetArea === bottomArea || targetArea === topArea) {
                        // Horizontally constrained, take height from client,
                        // or as fallback the current height.
                        newHeight = shellSurface.size.height || implicitHeight
                    } else if (targetArea === leftArea || targetArea === rightArea) {
                        // Vertically constrained, take width from client,
                        // or as fallback the current width.
                        newWidth = shellSurface.size.width || implicitWidth
                    }
                }

                if (newWidth <= 0 || newHeight <= 0) {
                    return
                }

                shellSurface.sendConfigure(Qt.size(newWidth, newHeight))

                if (keyboardLoader.item && shellSurfaceItem.activeFocus) {
                    // Note: This forces a reevaluation of Qt.inputMethod.keyboardRectangle on the client side.
                    // Without resetting the activeFocus, the new window size isn't taken into account and
                    // keyboardRectangle will have an incorrect value for the client.
                    rootTransformItem.forceActiveFocus()
                    shellSurfaceItem.forceActiveFocus()
                }
            }
        }
    }

    EmbeddedShell {
        onSurfaceAdded: (surface) => {
            shellSurfaceItemComponent.createObject(limboArea, { "shellSurface": surface } )
        }
    }

    TaskSwitcherInterface {
        id: taskSwitcherInterface

        viewModel: centerApplicationViewModel

        onOpenRequested: taskSwitcherLoader.item.open()
        onCloseRequested: taskSwitcherLoader.item.close()

        onCurrentViewChanged: {
            var entry = centerApplicationViewModel.findByUuid(currentView)

            if (!entry) {
                console.warn("Could not find", currentView, "in centerApplicationViewModel!")
                return
            }

            if (!centerArea.currentShellSurfaceItem || centerArea.currentShellSurfaceItem.uuid !== currentView) {
                console.log("selectSurface called due to task switcher activation of", currentView)
                centerArea.selectSurface(entry.surface, entry.view)
            }
        }
    }

    GlobalOverlayInterface {
        onShowRequested: (message) => {
            globalOverlayLoader.item.show(message)
        }

        onHideRequested: {
            if (globalOverlayLoader.active) {
                globalOverlayLoader.item.hide()
            }
        }
    }

    CompositorScreenInterface {
        id: dbusScreenInterface

        screenSaverActive: screenSaverController.screenSaverActive
        screenSaverEnabled: configuration.screenSaverEnabled
        screenSaverTimeoutSeconds: configuration.screenSaverTimeoutSeconds
        orientation: configuration.screenOrientation
        fullScreen: configuration.fullScreen

        onShowScreenSaver: screenSaverController.showScreenSaver()
    }

    ConfigurationHive {
        id: configuration

        property url taskSwitcherUrl: "DefaultTaskSwitcher/TaskSwitcher.qml"
        property url globalOverlayUrl: "DefaultGlobalOverlay/GlobalOverlay.qml"
        property url screenSaverUrl: "DefaultScreenSaver/ScreenSaver.qml"
        property url notificationUrl: "Notifications/Notification.qml"
        property int screenSaverTimeoutSeconds: 6
        property bool screenSaverMouseHoverSupport: false
        property bool screenSaverEnabled: false
        // size in pixels as seen by the OS before compositor controlled rotation
        property int screenWidth: (Qt.application.primaryScreen || Qt.application.screens[0]).width
        property int screenHeight: (Qt.application.primaryScreen || Qt.application.screens[0]).height
        // size in millimeters, as seen by the OS before compositor controlled rotation.
        // e.g. size of a common 10.1" display, seen by the OS in default widescreen
        property real screenPhysicalWidth: 219
        property real screenPhysicalHeight: 137
        // compositor controlled rotation, i.e. "0", "90", "180", "270"
        property string screenOrientation: "0"
        property bool fullScreen: false
        property color backgroundColor
    }
}
