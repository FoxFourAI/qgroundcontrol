import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import QGroundControl
import QGroundControl.FactControls
import QGroundControl.Controls
import QGroundControl.AppSettings

SettingsPage {
    objectName: "settingsPage_Video"
    property real _stringFieldWidth: ScreenTools.defaultFontPixelWidth * 30
    property var videoSource: QGroundControl.settingsManager.videoSettings.videoSource.rawValue
    property var autoStreamConfig: QGroundControl.settingsManager.foxFourSettings.autoConfigureStream.rawValue
    property bool sourceDisabled: videoSource === QGroundControl.settingsManager.videoSettings.disabledVideoSource
    property var isStreamSource: QGroundControl.videoManager.isStreamSource
    property var rtpLatencyVisible: !QGroundControl.settingsManager.videoSettings.lowLatencyMode.rawValue

    property var _videoSettings: QGroundControl.settingsManager.videoSettings
    property var _sourceManager: QGroundControl.corePlugin.videoSourceManager
    property var _sourceTypes: [_videoSettings.rtspVideoSource, _videoSettings.udp264VideoSource, _videoSettings.udp265VideoSource, _videoSettings.tcpVideoSource, _videoSettings.mpegtsVideoSource]
    property var _sourceTypeNames: ["RTSP", "UDP H.264", "UDP H.265", "TCP", "MPEG-TS"]

    function _currentUrl() {
        switch (videoSource) {
        case _videoSettings.rtspVideoSource: return _videoSettings.rtspUrl.rawValue
        case _videoSettings.tcpVideoSource: return _videoSettings.tcpUrl.rawValue
        default: return _videoSettings.udpUrl.rawValue
        }
    }

    function sectionVisible(index) {
        switch (index) {
        case 0: return (QGroundControl.settingsManager.videoSettings.videoSource.userVisible)
        case 1: return (!sourceDisabled && !autoStreamConfig) && (QGroundControl.settingsManager.videoSettings.rtspUrl.userVisible || QGroundControl.settingsManager.videoSettings.tcpUrl.userVisible || QGroundControl.settingsManager.videoSettings.udpUrl.userVisible)
        case 2: return (!sourceDisabled) && (QGroundControl.settingsManager.videoSettings.aspectRatio.userVisible || QGroundControl.settingsManager.videoSettings.disableWhenDisarmed.userVisible || QGroundControl.settingsManager.videoSettings.lowLatencyMode.userVisible || QGroundControl.settingsManager.videoSettings.rtpJitterLatencyMs.userVisible || QGroundControl.settingsManager.videoSettings.rtspAutoReconnect.userVisible || QGroundControl.settingsManager.videoSettings.forceCpuVideoPath.userVisible || QGroundControl.settingsManager.videoSettings.forceVideoDecoder.userVisible)
        case 3: return (QGroundControl.settingsManager.videoSettings.recordingFormat.userVisible || QGroundControl.settingsManager.videoSettings.enableStorageLimit.userVisible || QGroundControl.settingsManager.videoSettings.maxVideoSize.userVisible)
        default: return true
        }
    }

    SettingsGroupLayout {
        Layout.fillWidth: true
        heading: qsTranslate("Video.SettingsUI.json", "Video Source")
        headingDescription: autoStreamConfig ? qsTr("Mavlink camera stream is automatically configured") : ""
        visible: (sectionFilter === -1 || sectionFilter === 0) && (QGroundControl.settingsManager.videoSettings.videoSource.userVisible)
        enabled: !autoStreamConfig

        ColumnLayout {
            Layout.fillWidth: true
            spacing: ScreenTools.defaultFontPixelHeight / 4
            visible: QGroundControl.settingsManager.videoSettings.videoSource.userVisible

            LabelledFactComboBox {
                label: fact.label
                Layout.fillWidth: true
                fact: QGroundControl.settingsManager.videoSettings.videoSource
                indexModel: false
            }

            QGCLabel {
                Layout.fillWidth: true
                text: QGroundControl.settingsManager.videoSettings.videoSource.shortDescription
                visible: text !== ""
                font.pointSize: ScreenTools.smallFontPointSize
                wrapMode: Text.WordWrap
            }
        }
    }

    SettingsGroupLayout {
        Layout.fillWidth: true
        heading: qsTr("Saved Sources")
        visible: (sectionFilter === -1 || sectionFilter === 0) && _videoSettings.videoSource.userVisible
        enabled: !autoStreamConfig

        Repeater {
            model: _sourceManager.videoSources

            RowLayout {
                required property int index
                required property var modelData
                property bool isCurrent: modelData.type === videoSource && modelData.url === _currentUrl()

                Layout.fillWidth: true
                spacing: ScreenTools.defaultFontPixelWidth

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0

                    QGCLabel {
                        Layout.fillWidth: true
                        text: modelData.name
                        font.bold: isCurrent
                        elide: Text.ElideRight
                    }

                    QGCLabel {
                        Layout.fillWidth: true
                        text: _sourceTypeNames[_sourceTypes.indexOf(modelData.type)] + "  " + modelData.url
                        font.pointSize: ScreenTools.smallFontPointSize
                        elide: Text.ElideMiddle
                    }
                }

                QGCButton {
                    text: isCurrent ? qsTr("In use") : qsTr("Use")
                    enabled: !isCurrent
                    onClicked: _sourceManager.setSource(index)
                }

                QGCButton {
                    text: qsTr("Delete")
                    onClicked: _sourceManager.removeSource(index)
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: ScreenTools.defaultFontPixelWidth

            QGCTextField {
                id: newSourceName
                Layout.preferredWidth: ScreenTools.defaultFontPixelWidth * 15
                placeholderText: qsTr("Name")
            }

            QGCComboBox {
                id: newSourceType
                model: _sourceTypeNames
                sizeToContents: true
            }

            QGCTextField {
                id: newSourceUrl
                Layout.fillWidth: true
                Layout.preferredWidth: _stringFieldWidth
                placeholderText: newSourceType.currentIndex === 0 ? "rtsp://192.168.42.1:554/live" : "0.0.0.0:5600"
            }

            QGCButton {
                text: qsTr("Add")
                enabled: newSourceUrl.text.trim() !== ""
                onClicked: {
                    if (_sourceManager.addSource(newSourceName.text, _sourceTypes[newSourceType.currentIndex], newSourceUrl.text)) {
                        newSourceName.text = ""
                        newSourceUrl.text = ""
                    }
                }
            }
        }
    }

    SettingsGroupLayout {
        Layout.fillWidth: true
        heading: qsTranslate("Video.SettingsUI.json", "Connection")
        visible: (sectionFilter === -1 || sectionFilter === 1) && (!sourceDisabled && !autoStreamConfig) && (QGroundControl.settingsManager.videoSettings.rtspUrl.userVisible || QGroundControl.settingsManager.videoSettings.tcpUrl.userVisible || QGroundControl.settingsManager.videoSettings.udpUrl.userVisible)

        ColumnLayout {
            Layout.fillWidth: true
            spacing: ScreenTools.defaultFontPixelHeight / 4
            visible: (videoSource === QGroundControl.settingsManager.videoSettings.rtspVideoSource) && QGroundControl.settingsManager.videoSettings.rtspUrl.userVisible

            LabelledFactTextField {
                label: fact.label
                Layout.fillWidth: true
                fact: QGroundControl.settingsManager.videoSettings.rtspUrl
                textFieldPreferredWidth: _stringFieldWidth
            }

            QGCLabel {
                Layout.fillWidth: true
                text: QGroundControl.settingsManager.videoSettings.rtspUrl.shortDescription
                visible: text !== ""
                font.pointSize: ScreenTools.smallFontPointSize
                wrapMode: Text.WordWrap
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: ScreenTools.defaultFontPixelHeight / 4
            visible: (videoSource === QGroundControl.settingsManager.videoSettings.tcpVideoSource) && QGroundControl.settingsManager.videoSettings.tcpUrl.userVisible

            LabelledFactTextField {
                label: fact.label
                Layout.fillWidth: true
                fact: QGroundControl.settingsManager.videoSettings.tcpUrl
                textFieldPreferredWidth: _stringFieldWidth
            }

            QGCLabel {
                Layout.fillWidth: true
                text: QGroundControl.settingsManager.videoSettings.tcpUrl.shortDescription
                visible: text !== ""
                font.pointSize: ScreenTools.smallFontPointSize
                wrapMode: Text.WordWrap
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: ScreenTools.defaultFontPixelHeight / 4
            visible: (videoSource === QGroundControl.settingsManager.videoSettings.udp264VideoSource || videoSource === QGroundControl.settingsManager.videoSettings.udp265VideoSource || videoSource === QGroundControl.settingsManager.videoSettings.mpegtsVideoSource) && QGroundControl.settingsManager.videoSettings.udpUrl.userVisible

            LabelledFactTextField {
                label: fact.label
                Layout.fillWidth: true
                fact: QGroundControl.settingsManager.videoSettings.udpUrl
                textFieldPreferredWidth: _stringFieldWidth
            }

            QGCLabel {
                Layout.fillWidth: true
                text: QGroundControl.settingsManager.videoSettings.udpUrl.shortDescription
                visible: text !== ""
                font.pointSize: ScreenTools.smallFontPointSize
                wrapMode: Text.WordWrap
            }
        }
    }

    SettingsGroupLayout {
        Layout.fillWidth: true
        heading: qsTranslate("Video.SettingsUI.json", "Settings")
        visible: (sectionFilter === -1 || sectionFilter === 2) && (!sourceDisabled) && (QGroundControl.settingsManager.videoSettings.aspectRatio.userVisible || QGroundControl.settingsManager.videoSettings.disableWhenDisarmed.userVisible || QGroundControl.settingsManager.videoSettings.lowLatencyMode.userVisible || QGroundControl.settingsManager.videoSettings.rtpJitterLatencyMs.userVisible || QGroundControl.settingsManager.videoSettings.rtspAutoReconnect.userVisible || QGroundControl.settingsManager.videoSettings.forceCpuVideoPath.userVisible || QGroundControl.settingsManager.videoSettings.forceVideoDecoder.userVisible)

        ColumnLayout {
            Layout.fillWidth: true
            spacing: ScreenTools.defaultFontPixelHeight / 4
            visible: (!autoStreamConfig && isStreamSource) && QGroundControl.settingsManager.videoSettings.aspectRatio.userVisible

            LabelledFactTextField {
                label: fact.label
                Layout.fillWidth: true
                fact: QGroundControl.settingsManager.videoSettings.aspectRatio
            }

            QGCLabel {
                Layout.fillWidth: true
                text: QGroundControl.settingsManager.videoSettings.aspectRatio.shortDescription
                visible: text !== ""
                font.pointSize: ScreenTools.smallFontPointSize
                wrapMode: Text.WordWrap
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: ScreenTools.defaultFontPixelHeight / 4
            visible: (!autoStreamConfig && isStreamSource) && QGroundControl.settingsManager.videoSettings.disableWhenDisarmed.userVisible

            FactCheckBoxSlider {
                Layout.fillWidth: true
                text: fact.label
                fact: QGroundControl.settingsManager.videoSettings.disableWhenDisarmed
            }

            QGCLabel {
                Layout.fillWidth: true
                text: QGroundControl.settingsManager.videoSettings.disableWhenDisarmed.shortDescription
                visible: text !== ""
                font.pointSize: ScreenTools.smallFontPointSize
                wrapMode: Text.WordWrap
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: ScreenTools.defaultFontPixelHeight / 4
            visible: (!autoStreamConfig && isStreamSource && rtpLatencyVisible && QGroundControl.settingsManager.videoSettings.rtpJitterLatencyMs.userVisible) && QGroundControl.settingsManager.videoSettings.rtpJitterLatencyMs.userVisible

            LabelledFactTextField {
                label: fact.label
                Layout.fillWidth: true
                fact: QGroundControl.settingsManager.videoSettings.rtpJitterLatencyMs
            }

            QGCLabel {
                Layout.fillWidth: true
                text: QGroundControl.settingsManager.videoSettings.rtpJitterLatencyMs.shortDescription
                visible: text !== ""
                font.pointSize: ScreenTools.smallFontPointSize
                wrapMode: Text.WordWrap
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: ScreenTools.defaultFontPixelHeight / 4
            visible: (!autoStreamConfig && isStreamSource) && QGroundControl.settingsManager.videoSettings.rtspAutoReconnect.userVisible

            FactCheckBoxSlider {
                Layout.fillWidth: true
                text: fact.label
                fact: QGroundControl.settingsManager.videoSettings.rtspAutoReconnect
            }

            QGCLabel {
                Layout.fillWidth: true
                text: QGroundControl.settingsManager.videoSettings.rtspAutoReconnect.shortDescription
                visible: text !== ""
                font.pointSize: ScreenTools.smallFontPointSize
                wrapMode: Text.WordWrap
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: ScreenTools.defaultFontPixelHeight / 4
            visible: (QGroundControl.settingsManager.videoSettings.forceCpuVideoPath.userVisible) && QGroundControl.settingsManager.videoSettings.forceCpuVideoPath.userVisible

            FactCheckBoxSlider {
                Layout.fillWidth: true
                text: fact.label
                fact: QGroundControl.settingsManager.videoSettings.forceCpuVideoPath
            }

            QGCLabel {
                Layout.fillWidth: true
                text: QGroundControl.settingsManager.videoSettings.forceCpuVideoPath.shortDescription
                visible: text !== ""
                font.pointSize: ScreenTools.smallFontPointSize
                wrapMode: Text.WordWrap
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: ScreenTools.defaultFontPixelHeight / 4
            visible: QGroundControl.settingsManager.videoSettings.forceVideoDecoder.userVisible

            LabelledFactComboBox {
                label: fact.label
                Layout.fillWidth: true
                fact: QGroundControl.settingsManager.videoSettings.forceVideoDecoder
                indexModel: false
            }

            QGCLabel {
                Layout.fillWidth: true
                text: QGroundControl.settingsManager.videoSettings.forceVideoDecoder.shortDescription
                visible: text !== ""
                font.pointSize: ScreenTools.smallFontPointSize
                wrapMode: Text.WordWrap
            }
        }
    }

    SettingsGroupLayout {
        Layout.fillWidth: true
        heading: qsTranslate("Video.SettingsUI.json", "Local Video Storage")
        visible: (sectionFilter === -1 || sectionFilter === 3) && (QGroundControl.settingsManager.videoSettings.recordingFormat.userVisible || QGroundControl.settingsManager.videoSettings.enableStorageLimit.userVisible || QGroundControl.settingsManager.videoSettings.maxVideoSize.userVisible)

        ColumnLayout {
            Layout.fillWidth: true
            spacing: ScreenTools.defaultFontPixelHeight / 4
            visible: QGroundControl.settingsManager.videoSettings.recordingFormat.userVisible

            LabelledFactComboBox {
                label: fact.label
                Layout.fillWidth: true
                fact: QGroundControl.settingsManager.videoSettings.recordingFormat
                indexModel: false
            }

            QGCLabel {
                Layout.fillWidth: true
                text: QGroundControl.settingsManager.videoSettings.recordingFormat.shortDescription
                visible: text !== ""
                font.pointSize: ScreenTools.smallFontPointSize
                wrapMode: Text.WordWrap
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: ScreenTools.defaultFontPixelHeight / 4
            visible: QGroundControl.settingsManager.videoSettings.enableStorageLimit.userVisible

            FactCheckBoxSlider {
                Layout.fillWidth: true
                text: fact.label
                fact: QGroundControl.settingsManager.videoSettings.enableStorageLimit
            }

            QGCLabel {
                Layout.fillWidth: true
                text: QGroundControl.settingsManager.videoSettings.enableStorageLimit.shortDescription
                visible: text !== ""
                font.pointSize: ScreenTools.smallFontPointSize
                wrapMode: Text.WordWrap
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: ScreenTools.defaultFontPixelHeight / 4
            visible: QGroundControl.settingsManager.videoSettings.maxVideoSize.userVisible

            LabelledFactTextField {
                label: fact.label
                Layout.fillWidth: true
                fact: QGroundControl.settingsManager.videoSettings.maxVideoSize
                enabled: QGroundControl.settingsManager.videoSettings.enableStorageLimit.rawValue
            }

            QGCLabel {
                Layout.fillWidth: true
                text: QGroundControl.settingsManager.videoSettings.maxVideoSize.shortDescription
                visible: text !== ""
                font.pointSize: ScreenTools.smallFontPointSize
                wrapMode: Text.WordWrap
            }
        }
    }
}
