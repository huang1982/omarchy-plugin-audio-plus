// Parses `pw-dump` JSON into a snapshot keyed by object.serial (stable
// across id churn — app restarts, device replugs). Also provides diff-apply
// helpers that mutate QML ListModels in place so delegates survive a refresh.

function parseDump(jsonText) {
  var objects
  try {
    objects = JSON.parse(jsonText)
  } catch (e) {
    return null
  }
  if (!Array.isArray(objects)) return null

  var nodesById = {}
  var portsRaw = []
  var linksRaw = []
  var maxSerial = 0

  for (var i = 0; i < objects.length; i++) {
    var obj = objects[i]
    if (!obj || !obj.info) continue
    var props = obj.info.props || {}
    var serial = props["object.serial"] || 0
    if (serial > maxSerial) maxSerial = serial

    if (obj.type === "PipeWire:Interface:Node") {
      // Mirrors how pipewire-jack names JACK clients: nodes sharing a
      // node.description (or node.name when unset) become one client and
      // pool their ports.
      var groupKey = props["node.description"] || props["node.name"] || ("node-" + obj.id)
      nodesById[obj.id] = {
        serial: serial,
        id: obj.id,
        name: props["node.name"] || ("node-" + obj.id),
        description: props["node.description"] || "",
        mediaClass: props["media.class"] || "",
        groupKey: groupKey,
        ports: []
      }
    } else if (obj.type === "PipeWire:Interface:Port") {
      portsRaw.push({
        serial: serial,
        id: obj.id,
        name: props["port.name"] || ("port-" + obj.id),
        direction: obj.info.direction || props["port.direction"] || "",
        nodeId: props["node.id"],
        // For PortGroups' stereo pairing.
        channel: props["audio.channel"] || "",
        group: props["port.group"] || "",
        audio: !props["format.dsp"] || props["format.dsp"].indexOf("audio") !== -1
      })
    } else if (obj.type === "PipeWire:Interface:Link") {
      linksRaw.push({
        serial: serial,
        id: obj.id,
        state: obj.info.state || "",
        outputNodeId: obj.info["output-node-id"],
        outputPortId: obj.info["output-port-id"],
        inputNodeId: obj.info["input-node-id"],
        inputPortId: obj.info["input-port-id"]
      })
    }
  }

  var portIndex = {}
  var portSerialById = {}
  for (var p = 0; p < portsRaw.length; p++) {
    var port = portsRaw[p]
    var node = nodesById[port.nodeId]
    var nodeSerial = node ? node.serial : 0
    portIndex[port.serial] = {
      id: port.id, name: port.name, direction: port.direction, nodeSerial: nodeSerial
    }
    portSerialById[port.id] = port.serial
    if (node) {
      node.ports.push({
        serial: port.serial, id: port.id, name: port.name, direction: port.direction,
        nodeId: port.nodeId, channel: port.channel, group: port.group, audio: port.audio
      })
    }
  }

  // Merge nodes that share a display name (groupKey above) into one node.
  var groups = {}
  for (var nid in nodesById) {
    var groupedNode = nodesById[nid]
    var key = groupedNode.groupKey
    if (!groups[key]) groups[key] = []
    groups[key].push(groupedNode)
  }

  var nodes = []
  for (var gkey in groups) nodes.push(mergeNodeGroup(groups[gkey]))

  var links = []
  for (var l = 0; l < linksRaw.length; l++) {
    var link = linksRaw[l]
    var outSerial = portSerialById[link.outputPortId]
    var inSerial = portSerialById[link.inputPortId]
    if (outSerial === undefined || inSerial === undefined) continue
    links.push({
      serial: link.serial, id: link.id, state: link.state,
      outputPortSerial: outSerial, inputPortSerial: inSerial
    })
  }

  return { nodes: nodes, links: links, portIndex: portIndex, maxSerial: maxSerial }
}

// Every member already shares the same groupKey by construction, so any of
// them names the group identically — only their ports need unioning.
function mergeNodeGroup(members) {
  if (members.length === 1) {
    var only = members[0]
    return {
      serial: only.serial, name: only.name, description: only.description,
      mediaClass: only.mediaClass, ports: only.ports
    }
  }

  var minSerial = members[0].serial
  var ports = []
  for (var j = 0; j < members.length; j++) {
    if (members[j].serial < minSerial) minSerial = members[j].serial
    ports = ports.concat(members[j].ports)
  }

  // Merged-in members were named independently, so two can genuinely share
  // a port name (e.g. "output_FL") — suffix duplicates like JACK does.
  // Only the label changes; serial/id (what connections key on) are untouched.
  var seenNames = {}
  for (var k = 0; k < ports.length; k++) {
    var pname = ports[k].name
    seenNames[pname] = (seenNames[pname] || 0) + 1
    if (seenNames[pname] > 1) {
      ports[k] = Object.assign({}, ports[k], { name: pname + " #" + seenNames[pname] })
    }
  }

  return {
    serial: minSerial,
    name: members[0].groupKey,
    description: "",
    mediaClass: members[0].mediaClass,
    ports: ports
  }
}

// A smaller maxSerial than before means pipewire restarted (serials reset);
// the caller should rebuild wholesale instead of diffing.
function didServerRestart(prevMaxSerial, nextMaxSerial) {
  return prevMaxSerial > 0 && nextMaxSerial < prevMaxSerial
}

function categoryOf(mediaClass) {
  if (!mediaClass) return "middle"
  if (mediaClass.indexOf("Source") !== -1 || mediaClass.indexOf("Input") !== -1) return "left"
  if (mediaClass.indexOf("Sink") !== -1 || mediaClass.indexOf("Output") !== -1) return "right"
  return "middle"
}

function autoPosition(columnIndex, category) {
  var columnX = { left: 40, middle: 340, right: 640 }
  var x = columnX[category] !== undefined ? columnX[category] : columnX.middle
  return { x: x, y: 40 + columnIndex * 150 }
}

function findRowIndex(listModel, serial) {
  for (var i = 0; i < listModel.count; i++) {
    if (listModel.get(i).serial === serial) return i
  }
  return -1
}

// Mutates `nodesModel` in place: updates existing rows, appends new ones,
// removes vanished ones. Never touches x/y after first insert; skips a
// dragging row entirely so a concurrent poll can't clobber its position.
function applyNodeDiff(nodesModel, nodes, positions, draggingSerial) {
  var seenSerials = {}
  var categoryCounts = { left: 0, middle: 0, right: 0 }
  for (var e = 0; e < nodesModel.count; e++) {
    categoryCounts[categoryOf(nodesModel.get(e).mediaClass)]++
  }

  for (var n = 0; n < nodes.length; n++) {
    var node = nodes[n]
    seenSerials[node.serial] = true
    var index = findRowIndex(nodesModel, node.serial)
    if (index >= 0) {
      if (node.serial !== draggingSerial) {
        nodesModel.setProperty(index, "name", node.name)
        nodesModel.setProperty(index, "description", node.description)
        nodesModel.setProperty(index, "mediaClass", node.mediaClass)
        // JSON string: ListModel can't round-trip an array-of-objects role.
        nodesModel.setProperty(index, "ports", JSON.stringify(node.ports))
      }
    } else {
      var category = categoryOf(node.mediaClass)
      var saved = positions[node.name]
      // A saved entry can carry just `folded`/`split` with no x/y, so a
      // truthy entry doesn't necessarily mean a usable position.
      var pos = (saved && typeof saved.x === "number" && typeof saved.y === "number")
        ? saved : autoPosition(categoryCounts[category], category)
      categoryCounts[category]++
      nodesModel.append({
        serial: node.serial, name: node.name, description: node.description,
        mediaClass: node.mediaClass, ports: JSON.stringify(node.ports), x: pos.x, y: pos.y,
        // Every row needs the same roles up front: ListModel infers a row's
        // roles from whatever keys its first append() call included.
        split: false, splitOriginSerial: 0, splitRole: "",
        folded: (positions[node.name] && positions[node.name].folded) || false
      })
    }
  }

  // Split-part rows are synthetic, never in a real snapshot, so skip them
  // here — GraphView.syncSplitParts() owns their lifecycle instead.
  for (var r = nodesModel.count - 1; r >= 0; r--) {
    var row = nodesModel.get(r)
    if (row.splitOriginSerial) continue
    if (!seenSerials[row.serial]) nodesModel.remove(r)
  }
}

function applyLinkDiff(linksModel, links) {
  var seenSerials = {}
  for (var l = 0; l < links.length; l++) {
    var link = links[l]
    seenSerials[link.serial] = true
    var index = findRowIndex(linksModel, link.serial)
    if (index >= 0) {
      linksModel.setProperty(index, "state", link.state)
    } else {
      linksModel.append(link)
    }
  }
  for (var r = linksModel.count - 1; r >= 0; r--) {
    if (!seenSerials[linksModel.get(r).serial]) linksModel.remove(r)
  }
}
