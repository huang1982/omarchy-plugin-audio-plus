import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire
import qs.Ui
import qs.Commons
import qs.Commons as Commons
import "Model.js" as Model
import "alsa"
import "graph"
import "profiler"
import "pwtop"
import "panel"
import "graph/PositionStore.js" as PositionStore
import "profiler/PwProfilerModel.js" as PwProfilerModel
import "panel/Stats.js" as Stats
import "panel/Cursor.js" as Cursor
import "panel/Devices.js" as Devices
import "panel/Streams.js" as Streams
import "panel/Commands.js" as Commands

Panel {
  id: root
  moduleName: "omarchy.audioplus"
  ipcTarget: "omarchy.audioplus"

  readonly property var sink: Pipewire.defaultAudioSink
  readonly property var source: Pipewire.defaultAudioSource
  readonly property var nodes: Pipewire.nodes ? Pipewire.nodes.values : []
  readonly property var mprisPlayers: Mpris.players ? Mpris.players.values : []
  // Omarchy 4.5+ 加固了第三方插件对第一方服务的访问（firstPartyServiceFor 被限制），
  // 所以不再向 omarchy.media 取 activePlayer，自己从 MPRIS 列表里挑正在播放的那个。
  readonly property var activeMediaPlayer: Model.activeMprisPlayer(mprisPlayers)

  readonly property var candidateSinks: Devices.candidateSinks(nodes)
  readonly property var candidateSources: Devices.candidateSources(nodes)

  readonly property var candidatePlaybackStreams: appStreams(Model.isPlaybackStream)
  readonly property var candidateRecordingStreams: appStreams(Model.isRecordingStream)

  function appStreams(isKind) {
    return Devices.appStreams(nodes, isKind)
  }

  property var sinkAvailability: ({})
  property bool sinkAvailabilityLoaded: false

  property var cachedAudioSinks: []
  property var cachedAudioSources: []

  readonly property var rawAudioSinks: Devices.availableSinks(candidateSinks, sink, sinkAvailability, sinkAvailabilityLoaded)
  readonly property var rawAudioSources: Devices.withDefaultFirst(candidateSources, source)

  readonly property var audioSinks: Devices.orCached(rawAudioSinks, cachedAudioSinks, nodes)
  readonly property var audioSources: Devices.orCached(rawAudioSources, cachedAudioSources, nodes)

  readonly property var audioPlaybackStreams: Streams.shownStreams(candidatePlaybackStreams, playbackShowMode, playbackPactl)
  readonly property var audioRecordingStreams: Streams.shownStreams(candidateRecordingStreams, recordingShowMode, recordingPactl)

  // Panel-local snapshots, not the live PipeWire model: rebuilding a
  // Repeater mid-removal-signal has crashed Quickshell's Pipewire service.
  property var displayAudioSinks: []
  property var displayAudioSources: []
  property var displayAudioPlaybackStreams: []
  property var displayAudioRecordingStreams: []

  // Carry sub-notch touchpad deltas between wheel events.
  property real wheelAccumulator: 0

  // A DSP sink (speaker tuning, EasyEffects) can be the selected output
  // without being where loudness lives, so the bar icon's wheel/OSD must
  // track the physical sink instead. omarchy-audio-output-sink resolves that.
  property string volumeSinkName: ""

  readonly property var volumeSink: Devices.volumeSink(nodes, sink, volumeSinkName)

  // A timer below re-resolves too, in case a tuning appears or disappears.
  onSinkChanged: resolveVolumeSink()

  function resolveVolumeSink() {
    if (!volumeSinkProc.running) volumeSinkProc.running = true
  }

  readonly property real outputVolume: volumeSink && volumeSink.audio ? volumeSink.audio.volume : 0
  readonly property bool outputMuted: volumeSink && volumeSink.audio ? volumeSink.audio.muted : false
  readonly property bool inputMuted: source && source.audio ? source.audio.muted : false

  onRawAudioSinksChanged: if (rawAudioSinks.length > 0) cachedAudioSinks = rawAudioSinks
  onRawAudioSourcesChanged: if (rawAudioSources.length > 0) cachedAudioSources = rawAudioSources

  // Cursor shared by keyboard and mouse: "header" is the power switch,
  // "tabs" is the view button row, "content" is the active tab's row list.
  // selectedIndex is only meaningful for "content". Visuals key off
  // hasCursor/current, never containsMouse.
  property string focusSection: "content"
  property int selectedIndex: 0
  property bool cursorActive: false

  readonly property var tabDefs: [
    { id: "playback", label: "播放", icon: "󰐊" },
    { id: "recording", label: "录音", icon: "󰑊" },
    { id: "output", label: "输出", icon: "󰓃" },
    { id: "input", label: "输入", icon: "󰍬" },
    { id: "configuration", label: "配置", icon: "" },
    { id: "alsa", label: "ALSA 混音", icon: "A" },
    { id: "surround", label: "4.0 无线环绕", icon: "󰔂" },
    { id: "pwtop", label: "PW-TOP", icon: "󰓅" },
    { id: "graph", label: "连接图", icon: "󱁉" }
  ]
  readonly property int activeTabIndex: tabDefs.findIndex(function(t) { return t.id === activeView })
  property int tabCursorIndex: 0

  readonly property var tabIds: tabDefs.map(function(t) { return t.id })

  function cursorState() {
    return { cursorActive: cursorActive, focusSection: focusSection, selectedIndex: selectedIndex,
      tabCursorIndex: tabCursorIndex, activeView: activeView }
  }

  function cursorContext() {
    return { tabIds: tabIds, contentCount: contentCount(), wideView: wideView }
  }

  // activeView goes last: its change handler resets selectedIndex.
  function applyCursor(state) {
    cursorActive = state.cursorActive
    focusSection = state.focusSection
    selectedIndex = state.selectedIndex
    tabCursorIndex = state.tabCursorIndex
    activeView = state.activeView
  }

  function focusTabs() {
    applyCursor(Cursor.focusTabs(cursorState(), cursorContext()))
  }

  function stepTab(direction) {
    applyCursor(Cursor.stepTab(cursorState(), direction, cursorContext()))
  }

  // Survives closing the panel, so it reopens on the last tab.
  property string activeView: "output"
  readonly property bool wideView: activeView === "pwtop" || activeView === "graph"
  // A detached view keeps updating while the panel is closed.
  readonly property bool graphOnScreen: graphHost.detached || (opened && activeView === "graph")
  readonly property bool pwTopOnScreen: pwTopHost.detached || (opened && activeView === "pwtop")

  onActiveViewChanged: {
    selectedIndex = 0
    if (activeView === "configuration") refreshCards()
  }

  // Only channels that exist get a vote in anyAudible/toggleAllMuted below.
  readonly property bool hasOutput: !!(volumeSink && volumeSink.audio)
  readonly property bool hasInput: !!(source && source.audio)
  readonly property bool anyAudible: (hasOutput && !outputMuted) || (hasInput && !inputMuted)
  readonly property string toggleHint: anyAudible ? "静音" : "取消静音"

  readonly property color hoverFill: bar
    ? Style.hoverFillFor(bar.foreground, Commons.Color.accent)
    : "transparent"
  readonly property color mutedColor: bar ? Qt.darker(bar.foreground, 1.4) : "transparent"
  readonly property color selectedFill: bar
    ? Style.selectedFillFor(bar.foreground, Commons.Color.accent)
    : "transparent"

  // The rows the cursor walks. Configuration's are cards and the ALSA
  // mixer's are controls, not audio nodes.
  function contentRows() {
    if (activeView === "output") return displayAudioSinks
    if (activeView === "input") return displayAudioSources
    if (activeView === "playback") return displayAudioPlaybackStreams
    if (activeView === "recording") return displayAudioRecordingStreams
    if (activeView === "configuration") return cardsData
    if (activeView === "alsa") return alsaMixerView.rows
    if (activeView === "surround") return []
    return []
  }

  function contentCount() {
    return contentRows().length
  }

  function moveCursor(dy) {
    applyCursor(Cursor.move(cursorState(), dy, cursorContext()))
  }

  function setHeaderCursor() {
    cursorActive = true
    focusSection = "header"
  }

  function contentCursorAt(index) {
    return Cursor.contentCursorAt(cursorState(), index)
  }

  function setContentCursor(index) {
    cursorActive = true
    focusSection = "content"
    selectedIndex = index
  }

  function currentContentRow() {
    var rows = contentRows()
    var index = Cursor.rowIndex(cursorState(), rows.length)
    return index >= 0 ? rows[index] : null
  }

  function volumeCeiling(kind) {
    return Cursor.volumeCeiling(kind)
  }

  // h/l on a content row. Configuration cards have no volume.
  function adjustVolume(direction) {
    var row = currentContentRow()
    if (!row) return
    if (activeView === "alsa") { alsaMixerView.adjust(selectedIndex, direction); return }
    if (!row.audio) return
    row.audio.volume = Cursor.steppedVolume(row.audio.volume, direction, activeView)
  }

  // Enter/Space.
  function activateCursor() {
    if (focusSection === "header") { toggleAllMuted(); return }
    if (focusSection === "tabs") { activeView = tabDefs[tabCursorIndex].id; return }

    var row = currentContentRow()
    if (!row) return

    if (activeView === "configuration") { configTab.toggleDropdownAt(selectedIndex); return }
    if (activeView === "alsa") { alsaMixerView.activate(selectedIndex); return }
    if (activeView === "output") { setDefaultSink(row); return }
    if (activeView === "input") { setDefaultSource(row); return }
    if (row.audio) row.audio.muted = !row.audio.muted
  }

  onOpenedChanged: {
    PwProfiler.setInUse(root, opened)
    if (opened) {
      refreshDisplayAudioModels()
      focusSection = "content"
      selectedIndex = 0
      cursorActive = false
      Qt.callLater(resetScroll)
    } else {
      clearDisplayAudioModels()
    }
  }

  onAudioSinksChanged: {
    scheduleDisplayAudioModelRefresh()

    if (surroundEnabled && surroundBluetoothSinkName) {
      var found = false
      for (var i = 0; i < candidateSinks.length; i++) {
        if (candidateSinks[i] && candidateSinks[i].name === surroundBluetoothSinkName) {
          found = true
          break
        }
      }
      if (!found) surroundStatusText = "蓝牙设备已断开，后环绕路由可能失效"
    }
  }
  onAudioSourcesChanged: scheduleDisplayAudioModelRefresh()
  onAudioPlaybackStreamsChanged: scheduleDisplayAudioModelRefresh()
  onAudioRecordingStreamsChanged: scheduleDisplayAudioModelRefresh()

  function refreshDisplayAudioModels() {
    if (!opened) return
    // Restarting PipeWire tears its nodes down; rebuilding the panel's
    // Repeaters mid-removal has crashed Quickshell. Stay frozen while the
    // surround apply/remove process runs, then refresh once it exits.
    if (surroundBusy) return
    // Same for a card profile change: drop the rows rather than keep rows
    // whose nodes PipeWire is tearing down. profileSettleTimer refills them.
    if (profileSwitching) { clearDisplayAudioModels(); return }
    displayAudioSinks = Model.listSnapshot(audioSinks, nodes)
    displayAudioSources = Model.listSnapshot(audioSources, nodes)
    displayAudioPlaybackStreams = Model.listSnapshot(audioPlaybackStreams, nodes)
    displayAudioRecordingStreams = Model.listSnapshot(audioRecordingStreams, nodes)
    clampCursor()
  }

  function scheduleDisplayAudioModelRefresh() {
    if (!opened) return
    audioModelRefreshTimer.restart()
  }

  function clearDisplayAudioModels() {
    audioModelRefreshTimer.stop()
    displayAudioSinks = []
    displayAudioSources = []
    displayAudioPlaybackStreams = []
    displayAudioRecordingStreams = []
  }

  function resetScroll() {
    if (!scrollArea) return
    var flick = scrollArea.contentItem
    if (flick && flick.contentY !== undefined) flick.contentY = 0
  }

  // Keeps the cursor's row inside the viewport; rows call it on gaining hasCursor.
  function ensureCursorVisible(item) {
    if (!item || !scrollArea) return
    var flick = scrollArea.contentItem
    if (!flick || flick.contentY === undefined) return
    var pt = item.mapToItem(flick.contentItem || flick, 0, 0)
    var next = Cursor.scrollTarget({
      itemTop: pt.y, itemHeight: item.height || 0, contentY: flick.contentY,
      viewHeight: flick.height, contentHeight: flick.contentHeight || 0, margin: 6
    })
    if (next !== null) flick.contentY = next
  }

  function clampCursor() {
    applyCursor(Cursor.clamp(cursorState(), contentCount(), cursorContext()))
  }

  function outputIcon(volume) {
    return Devices.outputIcon(sink, outputMuted, volume === undefined ? outputVolume : volume)
  }

  function setOutputVolume(v) {
    if (!volumeSink || !volumeSink.audio) return outputVolume
    var volume = Math.max(0, Math.min(1, v))
    volumeSink.audio.volume = volume
    return volume
  }

  function showVolumeOsd(volume) {
    if (!bar || !bar.shell) return
    bar.shell.summon("omarchy.osd", JSON.stringify({
      icon: outputIcon(volume),
      value: Math.round(volume * 100)
    }))
  }

  function toggleAllMuted() {
    var mute = anyAudible
    if (hasOutput) volumeSink.audio.muted = mute
    if (hasInput) source.audio.muted = mute
  }

  // outputSetDefaultScript/inputSetDefaultScript let shell.json override the
  // stock omarchy-audio-*-set-default scripts.
  function setDefaultSink(node) {
    if (!node) return
    Pipewire.preferredDefaultAudioSink = node
    var argv = Commands.setDefaultDeviceArgs("output", node, root.setting("outputSetDefaultScript", ""))
    if (argv) Quickshell.execDetached(argv)
  }

  function setDefaultSource(node) {
    if (!node) return
    Pipewire.preferredDefaultAudioSource = node
    var argv = Commands.setDefaultDeviceArgs("input", node, root.setting("inputSetDefaultScript", ""))
    if (argv) Quickshell.execDetached(argv)
  }

  function updateSinkAvailability(raw) {
    sinkAvailability = Model.parseSinkAvailability(raw)
    sinkAvailabilityLoaded = true
  }

  function streamLabel(node) {
    return Model.streamLabel(node, mprisPlayers, displayAudioPlaybackStreams)
  }

  function streamRepresentsPlayer(node, player) {
    return Model.streamRepresentsPlayer(node, player, mprisPlayers, displayAudioPlaybackStreams)
  }

  // Quickshell's Pipewire service exposes neither cards nor which sink a
  // stream is linked to, so card profiles and stream routing go through pactl.
  property var cardsData: []

  // An open dropdown popup owns j/k; these pause keyCatcher meanwhile.
  property bool configDropdownOpen: false
  property bool streamRoutingDropdownOpen: false
  property bool alsaDropdownOpen: false
  property bool surroundDropdownOpen: false

  // ---- 4.0 wireless surround state (persisted in surround.json) ----
  property bool surroundEnabled: false
  property string surroundMainSinkName: ""
  property string surroundBluetoothSinkName: ""
  property int surroundDelayMs: 0
  property string surroundBassMode: "main" // "main" = fold LFE into front, "separate" = own device
  property string surroundBassSinkName: ""
  property string surroundCenterMode: "main" // "main" = fold center into front, "separate" = own device
  property string surroundCenterSinkName: ""
  property bool surroundBusy: false
  // What "enabled" was before the last apply/disable, so a failed operation
  // keeps whatever state the rollback actually left on disk.
  property bool surroundEnabledBeforeChange: false
  property string surroundStatusText: ""
  readonly property string surroundConfPath: Quickshell.env("HOME")
    + "/.config/pipewire/pipewire.conf.d/90-omarchy-surround-4.0.conf"
  // What the running loopback modules were built from. The drop-in is the only
  // copy the daemon reads, so reading it back is the one honest answer to "is
  // what I see running?" — it survives a shell restart, a hand edit, or a
  // state file written by an older version of this plugin.
  property var surroundApplied: null

  // True when what the tab shows is not what the loopback modules run. The
  // delay is an instantiation argument of libpipewire-module-loopback, so a
  // change only lands on the next apply (drop-in rewrite + daemon restart).
  property bool surroundPending: Commands.surroundPending(
    Commands.surroundSelection(surroundMainSinkName, surroundBluetoothSinkName,
      surroundDelayMs, surroundCenterMode, surroundCenterSinkName,
      surroundBassMode, surroundBassSinkName),
    surroundApplied)
  property string surroundAppliedDelayText: surroundApplied
    ? Math.round(Number(surroundApplied.delayMs) || 0) + " 毫秒"
    : "未知"

  // A card profile change (switching a card to pro-audio and back) makes
  // PipeWire destroy and recreate every node on that card. While that runs,
  // no row may hold a node that is about to be destroyed: the models are
  // emptied instead of rebuilt, and refilled once things settle.
  property bool profileSwitching: false

  // Filtered against the live nodes for the same reason the row models are:
  // a dropdown built from a list read mid-teardown would enumerate dead ones.
  readonly property var surroundMainSinks: Model.listSnapshot(Model.surroundMainSinkChoices(candidateSinks), nodes)
  readonly property var surroundBluetoothSinks: Model.listSnapshot(Model.surroundBluetoothSinkChoices(candidateSinks), nodes)
  readonly property var surroundBassSinks: Model.listSnapshot(Model.surroundExtraSinkChoices(candidateSinks, surroundMainSinkName), nodes)
  readonly property var surroundCenterSinks: Model.listSnapshot(Model.surroundExtraSinkChoices(candidateSinks, surroundMainSinkName), nodes)
  // A slider drag in progress; keeps the body ScrollView from stealing the
  // mouse grab out from under it on a tab whose rows overflow.
  property bool sliderDragging: false

  property string playbackShowMode: "apps"
  property string recordingShowMode: "apps"
  readonly property string streamFilterConfigPath: root.statePath("stream_filters.json")

  function setPlaybackShowMode(mode) {
    playbackShowMode = mode
    streamFilterFile.save()
  }

  function setRecordingShowMode(mode) {
    recordingShowMode = mode
    streamFilterFile.save()
  }

  function pactlStreamsFor(kind) {
    return kind === "playback" ? playbackPactl : recordingPactl
  }

  // `kind` is "playback" or "recording"; `target` a sink or source node.
  function moveStream(kind, stream, target) {
    if (!stream || !target) return
    var argv = Commands.moveStreamArgs(kind, Model.nodeSerial(stream), target.name)
    if (!argv) return
    moveStreamProc.command = argv
    moveStreamProc.running = true
  }

  function killStream(node, kind) {
    if (!node) return
    var argv = Commands.killStreamArgs(kind, Model.nodeSerial(node))
    if (!argv) return
    killStreamProc.command = argv
    killStreamProc.running = true
  }

  function openStreamContextMenu(row, x, y) {
    var pt = row.mapToItem(streamContextMenu, x, y)
    streamContextMenu.openAt(pt.x, pt.y, [{
      label: row.kind === "playback" ? "终止播放" : "终止录音",
      action: function() { root.killStream(row.node, row.kind) }
    }])
  }

  function updateCards(raw) {
    cardsData = Model.parseCards(raw)
  }

  function refreshCards() {
    if (!cardsProc.running) cardsProc.running = true
  }

  function setCardProfile(cardName, profileName) {
    var argv = Commands.setCardProfileArgs(cardName, profileName)
    if (!argv) return
    if (setCardProfileProc.running) return
    // Freeze the row models for the whole churn, not just the wpctl call.
    profileSwitching = true
    profileSettleTimer.stop()
    setCardProfileProc.command = argv
    setCardProfileProc.running = true
  }

  function runClickAction(settingName, fallback) {
    var cmd = root.setting(settingName, "")
    if (cmd) root.bar.run(cmd)
    else if (fallback) fallback()
  }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  PwObjectTracker { objects: root.candidateSinks }
  PwObjectTracker { objects: root.candidateSources }
  PwObjectTracker { objects: root.candidatePlaybackStreams }
  PwObjectTracker { objects: root.candidateRecordingStreams }

  Process {
    id: sinkAvailabilityProc
    command: ["omarchy-audio-sink-availability"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.updateSinkAvailability(text)
    }
  }

  Process {
    id: volumeSinkProc
    command: ["omarchy-audio-output-sink"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.volumeSinkName = String(text).trim()
    }
  }

  Timer {
    interval: 5000
    running: root.opened
    repeat: true
    triggeredOnStart: true
    onTriggered: if (!sinkAvailabilityProc.running) sinkAvailabilityProc.running = true
  }

  Timer {
    interval: 15000
    running: root.opened
    repeat: true
    triggeredOnStart: true
    onTriggered: root.resolveVolumeSink()
  }

  Timer {
    id: audioModelRefreshTimer
    interval: 75
    repeat: false
    onTriggered: root.refreshDisplayAudioModels()
  }

  // Nodes come back a few hundred ms after `wpctl set-card-profile` exits.
  Timer {
    id: profileSettleTimer
    interval: 700
    repeat: false
    onTriggered: {
      root.profileSwitching = false
      root.refreshCards()
      root.refreshDisplayAudioModels()
    }
  }

  Process {
    id: cardsProc
    command: ["pactl", "-f", "json", "list", "cards"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.updateCards(text)
    }
  }

  Process {
    id: setCardProfileProc
    onExited: {
      root.refreshCards()
      // Rebuild only after the nodes have settled, never mid-teardown.
      // Reach the timer by its bare id: going through the root object reads a
      // property that does not exist, leaving profileSwitching stuck true and
      // the lists permanently empty.
      if (root.profileSwitching) profileSettleTimer.restart()
    }
  }

  Timer {
    interval: 5000
    running: root.opened && root.activeView === "configuration"
    repeat: true
    triggeredOnStart: true
    onTriggered: root.refreshCards()
  }

  PactlStreams {
    panel: root
    id: playbackPactl
    listName: "sink-inputs"
    targetKey: "sink"
    candidates: root.candidatePlaybackStreams
  }

  PactlStreams {
    panel: root
    id: recordingPactl
    listName: "source-outputs"
    targetKey: "source"
    candidates: root.candidateRecordingStreams
  }

  Process {
    id: moveStreamProc
    onExited: {
      playbackPactl.refresh()
      recordingPactl.refresh()
    }
  }

  Process {
    id: killStreamProc
    onExited: {
      playbackPactl.refresh()
      recordingPactl.refresh()
    }
  }

  Timer {
    interval: 3000
    running: root.opened && (root.activeView === "playback" || root.activeView === "recording")
    repeat: true
    triggeredOnStart: true
    onTriggered: root.pactlStreamsFor(root.activeView).refresh()
  }

  // ---- Routing graph ----
  property var graphPositions: ({})
  readonly property string graphConfigPath: root.statePath("graph.json")

  // ---- Persisted state, in $XDG_STATE_HOME/omarchy/<plugin id> like other
  // Omarchy plugins. Files load once stateDirProcess has made the directory
  // and moved over any files from the old location.
  readonly property string stateDir: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state")
    + "/omarchy/huang.audioplus"
  readonly property string legacyStateDir: Quickshell.env("HOME") + "/.config/quickshell/cable-graph"
  property bool stateReady: false

  // "" until the directory is ready, so FileViews don't load early.
  function statePath(name) {
    return stateReady ? stateDir + "/" + name : ""
  }

  Component.onCompleted: stateDirProcess.running = true

  // Never overwrites a file already in the new place.
  Process {
    id: stateDirProcess
    command: ["sh", "-c", 'mkdir -p "$1" || exit 1
      cd "$2" 2>/dev/null || exit 0
      [ -e node_positions.json ] && [ ! -e "$1/graph.json" ] && mv node_positions.json "$1/graph.json"
      for f in stream_filters.json xrun_baseline.json; do
        [ -e "$f" ] && [ ! -e "$1/$f" ] && mv "$f" "$1/$f"
      done
      cd / && rmdir "$2" 2>/dev/null
      exit 0', "sh", root.stateDir, root.legacyStateDir]
    onExited: root.stateReady = true
  }

  PersistedJson {
    id: graphLayoutFile
    path: root.graphConfigPath
    serialize: function() { return PositionStore.serialize(root.graphPositions, graphView.currentView()) }
    // Shared by every monitor's panel; reloading keeps their layouts in sync.
    onLoaded: function(text) {
      root.graphPositions = PositionStore.load(text)
      graphView.applyView(PositionStore.loadView(text))
    }
  }

  PersistedJson {
    id: streamFilterFile
    path: root.streamFilterConfigPath
    serialize: function() { return Model.serializeStreamFilterConfig(root.playbackShowMode, root.recordingShowMode) }
    onLoaded: function(text) {
      var parsed = Model.parseStreamFilterConfig(text)
      root.playbackShowMode = parsed.playback
      root.recordingShowMode = parsed.recording
    }
  }

  // ---- 4.0 wireless surround persistence ----
  readonly property string surroundConfigPath: root.statePath("surround.json")

  PersistedJson {
    id: surroundConfigFile
    path: root.surroundConfigPath
    serialize: function() {
      return JSON.stringify({
        main: root.surroundMainSinkName,
        bluetooth: root.surroundBluetoothSinkName,
        enabled: root.surroundEnabled,
        delayMs: root.surroundDelayMs,
        bassMode: root.surroundBassMode,
        bass: root.surroundBassSinkName,
        centerMode: root.surroundCenterMode,
        center: root.surroundCenterSinkName
      })
    }
    onLoaded: function(text) {
      try {
        var obj = JSON.parse(text)
        root.surroundMainSinkName = obj.main || ""
        root.surroundBluetoothSinkName = obj.bluetooth || ""
        root.surroundEnabled = obj.enabled === true
        root.surroundDelayMs = Number(obj.delayMs || 0)
        root.surroundBassMode = obj.bassMode === "separate" ? "separate" : "main"
        root.surroundBassSinkName = obj.bass || ""
        root.surroundCenterMode = obj.centerMode === "separate" ? "separate" : "main"
        root.surroundCenterSinkName = obj.center || ""
      } catch (e) {}
    }
  }

  property FileView surroundConfView: FileView {
    path: root.surroundEnabled ? root.surroundConfPath : ""
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: root.surroundApplied = Commands.surroundAppliedFromText(text())
  }

  // ---- 4.0 wireless surround: selection, apply and state checks ----
  function saveSurroundConfig() {
    surroundConfigFile.save()
  }

  function setSurroundMainSink(name) {
    surroundMainSinkName = name
    saveSurroundConfig()
  }

  function setSurroundBluetoothSink(name) {
    surroundBluetoothSinkName = name
    saveSurroundConfig()
  }

  function setSurroundDelayMs(value) {
    var ms = Math.max(0, Math.min(2000, Math.round(Number(value) || 0)))
    if (ms === surroundDelayMs) return
    surroundDelayMs = ms
    saveSurroundConfig()
  }

  function setSurroundBassMode(mode) {
    surroundBassMode = mode === "separate" ? "separate" : "main"
    saveSurroundConfig()
  }

  function setSurroundBassSink(name) {
    surroundBassSinkName = name
    saveSurroundConfig()
  }

  function setSurroundCenterMode(mode) {
    surroundCenterMode = mode === "separate" ? "separate" : "main"
    saveSurroundConfig()
  }

  function setSurroundCenterSink(name) {
    surroundCenterSinkName = name
    saveSurroundConfig()
  }

  function applySurround(mainSink, btSink, delayMs, centerMode, centerSink, bassMode, bassSink) {
    if (!mainSink || !btSink) {
      surroundStatusText = "请选择主声卡和蓝牙设备"
      return
    }
    if (centerMode === "separate" && !centerSink) {
      surroundStatusText = "请选择中置输出声卡"
      return
    }
    if (bassMode === "separate" && !bassSink) {
      surroundStatusText = "请选择低音输出声卡"
      return
    }

    surroundBusy = true
    surroundStatusText = "正在启用 4.0 无线拆分..."
    surroundMainSinkName = mainSink
    surroundBluetoothSinkName = btSink
    surroundDelayMs = Math.max(0, Math.min(2000, Math.round(Number(delayMs) || 0)))
    surroundCenterMode = centerMode === "separate" ? "separate" : "main"
    surroundCenterSinkName = centerSink || ""
    surroundBassMode = bassMode === "separate" ? "separate" : "main"
    surroundBassSinkName = bassSink || ""
    // Preferences are saved now; "enabled" is only written once the drop-in is
    // in place and PipeWire is back (see surroundApplyProc.onExited).
    surroundEnabledBeforeChange = surroundEnabled
    surroundConfigFile.save()

    var argv = Commands.surroundApplyArgs(mainSink, btSink, surroundDelayMs,
      surroundCenterMode, surroundCenterSinkName, surroundBassMode, surroundBassSinkName)
    if (!argv) {
      surroundBusy = false
      surroundStatusText = "声卡名称无效，无法生成配置"
      return
    }
    // Close the panel before PipeWire restarts: a visible panel rebuilds its
    // Repeaters from the node list while nodes are being torn down, which
    // segfaults Quickshell's QML engine.
    root.close()
    surroundApplyProc.command = argv
    surroundApplyProc.running = true
  }

  // Same operation as enabling, run against the selection already in the
  // fields. It is the only way a changed delay or sink reaches the running
  // loopback modules, so the tab offers it as its own button.
  function reapplySurround() {
    applySurround(surroundMainSinkName, surroundBluetoothSinkName, surroundDelayMs,
      surroundCenterMode, surroundCenterSinkName, surroundBassMode, surroundBassSinkName)
  }

  function disableSurround() {
    surroundBusy = true
    surroundStatusText = "正在关闭 4.0 无线拆分..."
    // Same as apply: the flag flips only if the removal really succeeded.
    surroundEnabledBeforeChange = surroundEnabled
    surroundConfigFile.save()

    var argv = Commands.surroundRemoveArgs()
    root.close()
    surroundRemoveProc.command = argv
    surroundRemoveProc.running = true
  }

  function refreshSurroundState() {
    if (!surroundStateProc.running) surroundStateProc.running = true
  }

  function updateSurroundState(text) {
    var exists = String(text).indexOf("virtual_4.0_sink") !== -1
    if (surroundEnabled && !exists)
      surroundStatusText = "配置已启用，但虚拟 Sink 尚未出现"
    if (!surroundEnabled && exists)
      surroundStatusText = "虚拟 Sink 仍存在，可能未清理干净"
  }

  Process {
    id: surroundApplyProc
    onExited: function(code) {
      root.surroundBusy = false
      if (code === 0) {
        root.surroundEnabled = true
        root.surroundApplied = Commands.surroundSelection(
          root.surroundMainSinkName, root.surroundBluetoothSinkName,
          root.surroundDelayMs, root.surroundCenterMode, root.surroundCenterSinkName,
          root.surroundBassMode, root.surroundBassSinkName)
        root.surroundStatusText = "已启用。请在播放器中选择 Surround 4.0 (Virtual)"
      } else {
        // The script rolled the drop-in back, so the old state still holds.
        root.surroundEnabled = root.surroundEnabledBeforeChange
        root.surroundStatusText = code === 3
          ? "未改动：已有同名配置文件且不是本插件生成的"
          : code === 4
            ? "启用失败，已回滚到原来的配置"
            : "启用失败，请检查 PipeWire 配置"
      }
      // Refresh before persisting. The lists were last rebuilt while PipeWire
      // was tearing down, so they can be empty; a failing save must not skip
      // the refresh and leave the panel with no devices.
      root.refreshDisplayAudioModels()
      root.refreshSurroundState()
      root.saveSurroundConfig()
    }
  }

  Process {
    id: surroundRemoveProc
    onExited: function(code) {
      root.surroundBusy = false
      if (code === 0) {
        root.surroundEnabled = false
        root.surroundApplied = null
        root.surroundStatusText = "已关闭 4.0 无线拆分"
      } else {
        root.surroundEnabled = root.surroundEnabledBeforeChange
        root.surroundStatusText = code === 3
          ? "未删除：该配置文件不是本插件生成的"
          : code === 4
            ? "关闭失败，配置已恢复"
            : "关闭失败"
      }
      // Same order as the apply path: the panel must regain its device lists
      // even if writing the state file fails.
      root.refreshDisplayAudioModels()
      root.refreshSurroundState()
      root.saveSurroundConfig()
    }
  }

  Process {
    id: surroundStateProc
    command: ["pactl", "list", "short", "sinks"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.updateSurroundState(text)
    }
  }

  // Shared by every monitor's panel, so their xrun counts agree.
  // Registered while this panel is open (onOpenedChanged).
  readonly property var profiler: PwProfiler
  Component.onDestruction: PwProfiler.setInUse(root, false)

  Binding {
    target: PwProfiler
    property: "baselinePath"
    value: root.statePath("xrun_baseline.json")
    when: root.stateReady
  }

  // The default output's graph, else the biggest; rate/quantum/latency
  // come from it. Tooltips list every clock, biggest first.
  readonly property var mainGraph: PwProfilerModel.mainGraph(profiler.graphs, root.sink ? root.sink.id : -1)
  readonly property var clockGraphs: Stats.sortedGraphs(profiler.graphs)

  function perClockLines(format) {
    return Stats.perClockLines(root.clockGraphs, root.nodes, format)
  }

  // One line when every clock agrees, else a line per clock.
  function sharedOrPerClock(format) {
    return Stats.sharedOrPerClock(root.clockGraphs, root.nodes, format)
  }

  // Meters only run on graphs whose cycles the shell can keep up with.
  function meterAllowed(node) {
    if (!node) return false
    return Stats.meterAllowed(profiler.available, PwProfilerModel.graphFor(profiler.graphs, node.id))
  }

  function formatGraphLatency(g) {
    return PwProfilerModel.formatLatency(g.quantum, g.rate)
  }

  readonly property string xrunTip: {
    var _dep = profiler.xrunRevision
    return Stats.xrunTip(root.clockGraphs, root.nodes, profiler.graphXruns, profiler.xrunTotal)
  }

  Process {
    id: pwDumpProc
    command: ["pw-dump"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: graphView.applySnapshot(text)
    }
  }

  Timer {
    id: pwDumpTimer
    interval: 1500
    running: root.graphOnScreen
    repeat: true
    triggeredOnStart: true
    onTriggered: if (!pwDumpProc.running) pwDumpProc.running = true
  }

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.outputIcon()
    onPressed: function(b) {
      if (b === Qt.RightButton) root.toggleAllMuted()
      else if (b === Qt.MiddleButton) root.runClickAction("middleClickCommand", root.toggle)
      else root.toggle()
    }

    onWheelMoved: function(delta) {
      if (!root.hasOutput) return
      var wheel = Util.wheelSteps(root.wheelAccumulator, delta)
      root.wheelAccumulator = wheel.remainder
      if (wheel.steps === 0) return
      var volume = root.setOutputVolume(root.outputVolume + wheel.steps * Cursor.VOLUME_STEP)
      root.showVolumeOsd(volume)
    }
  }

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: keyCatcher
    contentWidth: panel.fittedContentWidth(root.wideView ? Style.space(960) : Style.space(420))
    contentHeight: panel.fittedContentHeight(
      header.implicitHeight + Style.space(14) + (root.wideView ? Style.space(640) : bodyColumn.implicitHeight),
      root.wideView ? Style.space(720) : Style.space(560)
    )

    Behavior on contentWidth { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
    Behavior on contentHeight { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      blocked: root.configDropdownOpen || root.streamRoutingDropdownOpen || root.alsaDropdownOpen
        || root.surroundDropdownOpen || streamContextMenu.visible
      onMoveRequested: function(dx, dy) {
        if (!root.cursorActive) { root.cursorActive = true; return }
        if (dy !== 0) { root.moveCursor(dy); return }
        if (dx === 0) return
        if (root.focusSection === "tabs") root.stepTab(dx > 0 ? 1 : -1)
        else root.adjustVolume(dx > 0 ? 1 : -1)
      }
      onActivateRequested: if (root.cursorActive) root.activateCursor()
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }
      onTextKey: function(t) {
        var action = Cursor.textKeyAction(t, root.activeView)
        if (action === "resetXruns") profiler.resetXruns()
        else if (action === "clearErrors") pwTopView.clearErrors()
        else if (action === "copy") pwTopView.copyToClipboard()
        else if (action === "mute" && root.cursorActive) {
          var row = root.currentContentRow()
          if (row && root.activeView === "alsa") alsaMixerView.toggleSwitch(root.selectedIndex)
          else if (row && row.audio) row.audio.muted = !row.audio.muted
        }
      }

      // Outside scrollArea so it stays put on every tab.
      Column {
        id: header
        anchors.top: parent.top
        anchors.left: parent.left
        // scrollArea's content width, so the tab bar lines up with the rows.
        width: root.wideView ? scrollArea.width : scrollArea.availableWidth
        spacing: Style.space(14)

        Item {
          id: heroItem
          width: parent.width
          implicitHeight: Math.max(heroIcon.implicitHeight, heroLabels.implicitHeight, powerSwitch.implicitHeight)

          Text {
            id: heroIcon
            text: root.outputIcon()
            color: root.bar.foreground
            font.family: root.bar.fontFamily
            font.pixelSize: Style.font.display
            opacity: root.outputMuted ? 0.5 : 1.0
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
          }

          ToggleSwitch {
            id: powerSwitch
            checked: root.anyAudible
            hasCursor: root.cursorActive && root.focusSection === "header"
            foreground: root.bar.foreground
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            onHovered: function(on) { if (on) root.setHeaderCursor() }
            onToggled: root.toggleAllMuted()

            PanelToolTip {
              visible: powerSwitch.containsMouse
              text: root.toggleHint
              fontFamily: root.bar.fontFamily
            }
          }

          Column {
            id: heroLabels
            anchors.left: heroIcon.right
            anchors.leftMargin: Style.space(14)
            anchors.right: parent.right
            anchors.rightMargin: powerSwitch.width + Style.space(18)
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(2)

            Text {
              text: "音频"
              color: root.bar.foreground
              font.family: root.bar.fontFamily
              font.pixelSize: Style.font.title
              font.bold: true
              elide: Text.ElideRight
              width: parent.width
            }

            Text {
              text: "视图 · " + (root.activeTabIndex >= 0 ? root.tabDefs[root.activeTabIndex].label : "")
              color: root.mutedColor
              font.family: root.bar.fontFamily
              font.pixelSize: Style.font.caption
              font.bold: true
              font.letterSpacing: 1.2
              elide: Text.ElideRight
              width: parent.width
            }
          }
        }

        StatsStrip {
          id: statsGrid
          anchors.right: parent.right
          width: tabRow.width
          panel: root
        }

        PanelSeparator {
          foreground: root.bar.foreground
        }

        // Normal panel width, right-aligned: wide views grow the panel
        // leftward, so the buttons stay put on screen.
        Row {
          id: tabRow
          anchors.right: parent.right
          // fittedContentWidth includes the card's inner padding.
          width: Math.min(parent.width, panel.fittedContentWidth(Style.space(420)) - (panel.contentWidth - keyCatcher.width))
          spacing: Style.space(8)
          readonly property real buttonWidth: (width - spacing * (root.tabDefs.length - 1)) / root.tabDefs.length

          Repeater {
            model: root.tabDefs

            Button {
              id: tabButton
              required property var modelData
              required property int index
              property bool mouseOver: false
              width: tabRow.buttonWidth
              iconText: modelData.icon
              foreground: root.bar.foreground
              fontFamily: root.bar.fontFamily
              iconSize: Style.font.subtitle * 1.5
              horizontalPadding: Style.space(5)
              verticalPadding: Style.space(2)
              selected: root.activeView === modelData.id
              hasCursor: root.cursorActive && root.focusSection === "tabs" && root.tabCursorIndex === index
              onHovered: function(on) {
                mouseOver = on
                // Leaving hides the cursor hover put here; a key press restores it.
                if (!on) {
                  if (root.focusSection === "tabs" && root.tabCursorIndex === index) root.cursorActive = false
                  return
                }
                root.cursorActive = true
                root.focusSection = "tabs"
                root.tabCursorIndex = index
              }
              onClicked: root.activeView = modelData.id

              PanelToolTip {
                visible: tabButton.mouseOver
                text: tabButton.modelData.label
                fontFamily: root.bar.fontFamily
              }
            }
          }
        }

        PanelSeparator {
          foreground: root.bar.foreground
        }
      }

      ScrollView {
        id: scrollArea
        anchors.top: header.bottom
        anchors.topMargin: Style.space(14)
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        visible: !root.wideView
        clip: true

        readonly property bool overflowing: bodyColumn.implicitHeight > height
        // Rows stop short of the scrollbar so grabbing it never hits a slider.
        readonly property real gutterWidth: overflowing ? scrollBar.width + Style.space(6) : 0

        ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
        // Always visible and easy to grab; a custom bar must be placed by hand.
        ScrollBar.vertical: ScrollBar {
          id: scrollBar
          parent: scrollArea
          x: scrollArea.width - width
          y: scrollArea.topPadding
          height: scrollArea.availableHeight
          policy: scrollArea.overflowing ? ScrollBar.AlwaysOn : ScrollBar.AlwaysOff
          padding: Style.space(2)
          implicitWidth: Style.space(10)
          minimumSize: 0.1

          contentItem: Rectangle {
            implicitWidth: Style.space(6)
            radius: width / 2
            color: root.bar.foreground
            opacity: scrollBar.pressed ? 0.6 : (scrollBar.hovered ? 0.45 : 0.25)
            Behavior on opacity { NumberAnimation { duration: 100 } }
          }
          background: Rectangle {
            radius: width / 2
            color: root.bar.foreground
            opacity: 0.06
          }
        }
        Binding {
          target: scrollArea.contentItem
          property: "interactive"
          value: bodyColumn.implicitHeight > scrollArea.height && !root.sliderDragging
        }

        Column {
          id: bodyColumn
          width: scrollArea.availableWidth - scrollArea.gutterWidth
          spacing: Style.space(14)

          DevicesTab {
            width: parent.width
            visible: root.activeView === "output"
            panel: root
            kind: "output"
            devices: root.displayAudioSinks
            rowWidth: bodyColumn.width
          }

          DevicesTab {
            width: parent.width
            visible: root.activeView === "input"
            panel: root
            kind: "input"
            devices: root.displayAudioSources
            rowWidth: bodyColumn.width
          }

          StreamsTab {
            width: parent.width
            visible: root.activeView === "playback"
            panel: root
            kind: "playback"
            streams: root.displayAudioPlaybackStreams
            showMode: root.playbackShowMode
            loaded: playbackPactl.loaded
            rowWidth: bodyColumn.width
            onShowModeCycled: function(direction) {
              root.setPlaybackShowMode(Model.cycleStreamShowMode(root.playbackShowMode, direction))
            }
          }

          StreamsTab {
            width: parent.width
            visible: root.activeView === "recording"
            panel: root
            kind: "recording"
            streams: root.displayAudioRecordingStreams
            showMode: root.recordingShowMode
            loaded: recordingPactl.loaded
            rowWidth: bodyColumn.width
            onShowModeCycled: function(direction) {
              root.setRecordingShowMode(Model.cycleStreamShowMode(root.recordingShowMode, direction))
            }
          }

          ConfigTab {
            id: configTab
            width: parent.width
            visible: root.activeView === "configuration"
            panel: root
            cards: root.cardsData
            rowWidth: bodyColumn.width
          }

          // ---- ALSA mixer (hardware controls of one card) ----
          AlsaMixerView {
            id: alsaMixerView
            width: parent.width
            visible: root.activeView === "alsa"
            panel: root
            active: root.opened && root.activeView === "alsa"
            bar: root.bar
            fontFamily: root.bar.fontFamily
            foreground: root.bar.foreground
          }

          SurroundTab {
            width: parent.width
            visible: root.activeView === "surround"
            panel: root
          }
        }
      }

      WheelRouter {
        anchors.fill: scrollArea
        scrollView: scrollArea
        scrollable: scrollArea.overflowing
      }

      DetachableView {
        id: graphHost
        anchors.top: header.bottom
        anchors.topMargin: Style.space(14)
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        visible: root.activeView === "graph"
        title: "音频连接图"
        // The window takes over, so the panel gets out of the way.
        onDetachedChanged: if (detached) root.close()
        fontFamily: root.bar.fontFamily
        foreground: root.bar.foreground

        GraphView {
          id: graphView
          anchors.fill: parent
          fontFamily: root.bar.fontFamily
          positions: root.graphPositions
          onNodeMoved: function(name, x, y) {
            root.graphPositions = PositionStore.withPosition(root.graphPositions, name, x, y)
            graphLayoutFile.save()
          }
          onNodeFoldChanged: function(name, folded) {
            root.graphPositions = PositionStore.withFolded(root.graphPositions, name, folded)
            graphLayoutFile.save()
          }
          onViewMoved: graphLayoutFile.save()
          onNodeSplitChanged: function(name, split) {
            root.graphPositions = PositionStore.withSplit(root.graphPositions, name, split)
            graphLayoutFile.save()
          }
        }
      }

      DetachableView {
        id: pwTopHost
        anchors.top: header.bottom
        anchors.topMargin: Style.space(14)
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        visible: root.activeView === "pwtop"
        title: "pw-top"
        // The window takes over, so the panel gets out of the way.
        onDetachedChanged: if (detached) root.close()
        fontFamily: root.bar.fontFamily
        foreground: root.bar.foreground

        PwTopView {
          id: pwTopView
          anchors.fill: parent
          active: root.pwTopOnScreen
          toolbarRightInset: pwTopHost.detachButtonReserve
          fontFamily: root.bar.fontFamily
          foreground: root.bar.foreground
        }
      }

      PanelContextMenu {
        id: streamContextMenu
      }
    }
  }
}
