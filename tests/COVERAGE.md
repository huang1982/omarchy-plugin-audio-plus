# Coverage map

Each plugin function and the test files that call it. Regenerate with the
command in tests/README.md.

## alsa/AlsaMixerModel.js

- `parseCards`: tst_AlsaMixerModel.qml
- `pickCard`: tst_AlsaMixerModel.qml
- `cardById`: tst_AlsaMixerModel.qml
- `newDirection`: tst_AlsaMixerModel.qml
- `addReading`: tst_AlsaMixerModel.qml
- `isMetaLine`: tst_AlsaMixerModel.qml
- `parseControls`: tst_AlsaMixerModel.qml
- `parseQuoted`: tst_AlsaMixerModel.qml
- `readChannelLine`: tst_AlsaMixerModel.qml
- `hasCap`: tst_AlsaMixerModel.qml
- `finalize`: tst_AlsaMixerModel.qml
- `controlSpec`: tst_AlsaMixerModel.qml
- `volumeArgs`: tst_AlsaMixerModel.qml
- `switchArgs`: tst_AlsaMixerModel.qml
- `enumArgs`: tst_AlsaMixerModel.qml
- `cycleEnum`: tst_AlsaMixerModel.qml
- `eventTouchesCard`: tst_AlsaMixerModel.qml
- `flattenRows`: tst_AlsaMixerModel.qml
- `rowReading`: tst_AlsaMixerModel.qml
- `rowHasSwitch`: tst_AlsaMixerModel.qml

## CommandQueue.js

- `newQueue`: tst_CommandQueue.qml
- `enqueue`: tst_CommandQueue.qml
- `take`: tst_CommandQueue.qml
- `size`: tst_CommandQueue.qml

## graph/GeometryUtils.js

- `linkControlPoints`: tst_GeometryUtils.qml
- `cubicPointAt`: tst_GeometryUtils.qml
- `distanceToCubic`: tst_GeometryUtils.qml
- `distanceToSegment`: tst_GeometryUtils.qml
- `zoomAtPoint`: tst_GeometryUtils.qml
- `resolveOverlaps`: tst_GeometryUtils.qml
- `distanceToRect`: tst_GeometryUtils.qml

## graph/GraphLogic.js

- `linkAtPoint`: tst_GraphLogic.qml
- `connectionsForPort`: tst_GraphLogic.qml
- `portConnections`: tst_GraphLogic.qml
- `portMenuModel`: tst_GraphLogic.qml
- `beginDrag`: tst_GraphLogic.qml
- `draggedPositions`: tst_GraphLogic.qml
- `viewToCanvas`: tst_GraphLogic.qml
- `normalizedRect`: tst_GraphLogic.qml
- `nodesInRect`: tst_GraphLogic.qml
- `mergePinned`: tst_GraphLogic.qml
- `resetTransientState`: tst_GraphLogic.qml
- `splitPartSerials`: tst_GraphLogic.qml
- `splitPlan`: tst_GraphLogic.qml
- `nodeMenuModel`: tst_GraphLogic.qml
- `nearestDrop`: tst_GraphLogic.qml
- `linkPlan`: tst_GraphLogic.qml
- `describeLinkPlan`: tst_GraphLogic.qml
- `pwLinkArgs`: tst_GraphLogic.qml
- `linkCommands`: tst_GraphLogic.qml
- `isLinked`: tst_GraphLogic.qml
- `savedLayoutChanges`: tst_GraphLogic.qml

## graph/PortColors.js

- `forDirection`: tst_PortColors.qml

## graph/PortGroups.js

- `channelOf`: tst_PortGroups.qml
- `sameNameStem`: tst_PortGroups.qml
- `rightPartnerOf`: tst_PortGroups.qml
- `canPair`: tst_PortGroups.qml
- `groupPorts`: tst_PortGroups.qml
- `linkPairs`: tst_PortGroups.qml

## graph/PositionStore.js

- `parseLayout`: tst_PositionStore.qml
- `load`: tst_PositionStore.qml
- `hasPosition`: tst_PositionStore.qml
- `serialize`: tst_PositionStore.qml
- `withPatch`: tst_PositionStore.qml
- `clampZoom`: tst_PositionStore.qml
- `loadView`: tst_PositionStore.qml
- `withPosition`: tst_PositionStore.qml
- `withFolded`: tst_PositionStore.qml
- `withSplit`: tst_PositionStore.qml

## graph/PwDumpModel.js

- `parseDump`: tst_PwDumpModel.qml
- `mergeNodeGroup`: tst_PwDumpModel.qml
- `didServerRestart`: tst_PwDumpModel.qml
- `categoryOf`: tst_PwDumpModel.qml
- `autoPosition`: tst_PwDumpModel.qml
- `findRowIndex`: tst_PwDumpModel.qml
- `applyNodeDiff`: tst_PwDumpModel.qml
- `applyLinkDiff`: tst_PwDumpModel.qml

## Model.js

- `isPlaybackStream`: tst_Devices.qml,tst_Model.qml
- `isRecordingStream`: tst_Devices.qml,tst_Model.qml
- `isInternalStreamName`: tst_Model.qml
- `isEventRoleStream`: tst_Model.qml
- `nodeSerial`: tst_Model.qml
- `parseJsonArray`: tst_Model.qml
- `parseStreamRouting`: tst_Model.qml
- `parseStreamClientMap`: tst_Model.qml
- `normalizeStreamShowMode`: tst_Model.qml
- `cycleStreamShowMode`: tst_Model.qml
- `streamShowModeLabel`: tst_Model.qml
- `parseStreamFilterConfig`: tst_Model.qml
- `serializeStreamFilterConfig`: tst_Model.qml
- `isAudioSource`: tst_Model.qml
- `isLiveNode`: tst_Model.qml
- `listSnapshot`: tst_Model.qml
- `parseSinkAvailability`: tst_Model.qml
- `friendlyDeviceLabel`: tst_Model.qml
- `nodeProps`: tst_Model.qml
- `nodeLabel`: tst_Model.qml
- `nodeTextBlob`: tst_Model.qml
- `isHeadphones`: tst_Model.qml
- `sinkGlyph`: tst_Model.qml
- `sourceGlyph`: tst_Model.qml
- `friendlyStreamLabel`: tst_Model.qml
- `streamLabelKey`: tst_Model.qml
- `streamLabelIsGeneric`: tst_Model.qml
- `rawStreamLabel`: tst_Model.qml
- `mprisPlayerLabel`: tst_Model.qml
- `mprisPlayerIsProxy`: tst_Model.qml
- `streamRepresentsMprisPlayer`: tst_Model.qml
- `mprisLabelsFor`: tst_Model.qml
- `matchingMprisStreamLabel`: tst_Model.qml
- `unmatchedMprisStreamLabel`: tst_Model.qml
- `streamLabel`: tst_Model.qml
- `streamRepresentsPlayer`: tst_Model.qml
- `cardGlyph`: tst_Model.qml
- `parseCards`: tst_Model.qml
- `isBluetoothSink`: 
- `isUsbSink`: 
- `isVirtualSurroundSink`: 
- `surroundMainSinkChoices`: 
- `surroundBluetoothSinkChoices`: 
- `surroundExtraSinkChoices`: 

## panel/Commands.js

- `setDefaultDeviceArgs`: tst_Commands.qml
- `moveStreamArgs`: tst_Commands.qml
- `killStreamArgs`: tst_Commands.qml
- `setCardProfileArgs`: tst_Commands.qml
- `copyArgs`: tst_Commands.qml
- `validSurroundSinkName`: 
- `surroundMode`: 
- `surroundFrontPosition`: 
- `surroundConfigText`: 
- `surroundApplyArgs`: 
- `surroundRemoveArgs`: 

## panel/Cursor.js

- `withChanges`: tst_Cursor.qml
- `activeTabIndex`: tst_Cursor.qml
- `focusTabs`: tst_Cursor.qml
- `stepTab`: tst_Cursor.qml
- `move`: tst_Cursor.qml
- `clamp`: tst_Cursor.qml
- `contentCursorAt`: tst_Cursor.qml
- `rowIndex`: tst_Cursor.qml
- `volumeCeiling`: tst_Cursor.qml
- `steppedVolume`: tst_Cursor.qml
- `scrollTarget`: tst_Cursor.qml
- `textKeyAction`: tst_Cursor.qml

## panel/Devices.js

- `filterNodes`: tst_Devices.qml
- `candidateSinks`: tst_Devices.qml
- `candidateSources`: tst_Devices.qml
- `appStreams`: tst_Devices.qml
- `sinkAvailable`: tst_Devices.qml
- `withDefaultFirst`: tst_Devices.qml
- `availableSinks`: tst_Devices.qml
- `retainLive`: tst_Devices.qml
- `orCached`: tst_Devices.qml
- `volumeSink`: tst_Devices.qml
- `outputIcon`: tst_Devices.qml
- `profileOptions`: tst_Devices.qml

## panel/Stats.js

- `sortedGraphs`: tst_Stats.qml
- `clockLabel`: tst_Stats.qml
- `perClockLines`: tst_Stats.qml
- `sharedOrPerClock`: tst_Stats.qml
- `meterAllowed`: tst_Stats.qml
- `xrunTip`: tst_Stats.qml

## panel/Streams.js

- `visibleForShowMode`: tst_Streams.qml
- `shownStreams`: tst_Streams.qml
- `routingOptions`: tst_Streams.qml
- `routingValue`: tst_Streams.qml
- `targetByName`: tst_Streams.qml
- `rowGlyph`: tst_Streams.qml
- `smoothPeak`: tst_Streams.qml

## profiler/PwProfilerModel.js

- `parseProfiler`: tst_PwProfilerModel.qml
- `isOwnProbe`: tst_PwProfilerModel.qml
- `nodeEntry`: tst_PwProfilerModel.qml
- `parseRate`: tst_PwProfilerModel.qml
- `graphFor`: tst_PwProfilerModel.qml
- `mainGraph`: tst_PwProfilerModel.qml
- `nodeCount`: tst_PwProfilerModel.qml
- `newXrunLedger`: tst_PwProfilerModel.qml
- `recordXruns`: tst_PwProfilerModel.qml
- `loadBaseline`: tst_PwProfilerModel.qml
- `restoreBaseline`: tst_PwProfilerModel.qml
- `serializeBaseline`: tst_PwProfilerModel.qml
- `resetXruns`: tst_PwProfilerModel.qml
- `nodeXruns`: tst_PwProfilerModel.qml
- `totalXruns`: tst_PwProfilerModel.qml
- `graphXruns`: tst_PwProfilerModel.qml
- `formatLoad`: tst_PwProfilerModel.qml
- `formatSampleRate`: tst_PwProfilerModel.qml
- `formatLatency`: tst_PwProfilerModel.qml

## pwtop/CycleFramer.js

- `newFramer`: tst_CycleFramer.qml
- `push`: tst_CycleFramer.qml
- `takeLatest`: tst_CycleFramer.qml
- `reset`: tst_CycleFramer.qml

## pwtop/PwTopModel.js

- `parseLine`: tst_PwTopModel.qml
- `applyErrBaseline`: tst_PwTopModel.qml
- `parseCycle`: tst_PwTopModel.qml
- `runningCount`: tst_PwTopModel.qml

## WheelMath.js

- `sliderValue`: tst_WheelMath.qml
- `scrollDelta`: tst_WheelMath.qml
- `scrolledContentY`: tst_WheelMath.qml
- `latch`: tst_WheelMath.qml
- `target`: tst_WheelMath.qml

