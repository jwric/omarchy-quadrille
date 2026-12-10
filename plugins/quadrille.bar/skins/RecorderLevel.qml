import QtQuick
import Quickshell.Services.Pipewire

// How loud, from 0 to 1, the microphone a screen recording takes in is: stock
// Omarchy 4.6 glows the recording indicator with it, so a take that hears
// nothing (a muted or wrong input) shows a still ring before it is wasted. This
// is that reading, from the recorder's own capture stream, drawn by
// QIndicators as the pixels of the disc.
//
// The microphone is the source linked into the recorder's capture stream, not
// whatever the default input is now. Desktop audio comes from a sink and is
// left out, so a recording with no microphone reads 0. Only while `listening`
// does it look at the graph.
Item {
  id: root

  // A recording is running and its indicator is on this bar.
  property bool listening: false
  // 0 to 1. Rises at once with each syllable and falls back over a few frames,
  // so speech reads as a pulse rather than a flicker.
  property real level: 0

  // Tracked, because a node's properties, which name the program behind it,
  // stay empty until it is bound.
  readonly property var captureStreams: {
    if (!listening || !Pipewire.nodes) return []
    var nodes = Pipewire.nodes.values
    var streams = []
    for (var i = 0; i < nodes.length; i++) {
      if (nodes[i] && nodes[i].isStream && !nodes[i].isSink) streams.push(nodes[i])
    }
    return streams
  }

  // The level meter reads typed nodes only, which `audio` marks.
  readonly property var recordedMicrophone: {
    if (!listening || !Pipewire.linkGroups) return null
    var groups = Pipewire.linkGroups.values
    for (var i = 0; i < groups.length; i++) {
      var source = groups[i].source
      var stream = groups[i].target
      if (!source || !stream || !isRecorder(stream)) continue
      if (source.isSink || source.isStream || !source.audio) continue
      return source
    }
    return null
  }

  function isRecorder(node) {
    var binary = node.properties ? node.properties["application.process.binary"] : ""
    return binary === "gpu-screen-recorder" || binary === "wf-recorder"
  }

  // Quickshell reports the peak on the cubic scale PipeWire volumes use, so
  // 60 * log10 of it is decibels. A quiet room sits below -45 dBFS and speech
  // near the microphone up to about -15, which spans the whole range.
  function followPeak(peak) {
    var next = peak > 0 ? Math.max(0, Math.min(1, (60 * Math.log(peak) / Math.LN10 + 45) / 30)) : 0
    level = next > level ? next : level + (next - level) * 0.15
  }

  onRecordedMicrophoneChanged: if (!recordedMicrophone) level = 0

  PwObjectTracker { objects: root.captureStreams }

  PwNodePeakMonitor {
    node: root.recordedMicrophone
    enabled: !!root.recordedMicrophone
    onPeakChanged: root.followPeak(peak)
  }
}
