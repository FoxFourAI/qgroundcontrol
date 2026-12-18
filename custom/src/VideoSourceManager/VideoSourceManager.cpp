#include "VideoSourceManager.h"

#include <QtCore/QSettings>

#include "Fact.h"
#include "SettingsManager.h"
#include "VideoSettings.h"

namespace {

constexpr const char* kListKey = "FoxFourVideoSources";
constexpr const char* kNameKey = "name";
constexpr const char* kTypeKey = "type";
constexpr const char* kUrlKey = "url";

bool isUdpType(const QString& type)
{
    return type == VideoSettings::videoSourceUDPH264 || type == VideoSettings::videoSourceUDPH265 ||
           type == VideoSettings::videoSourceMPEGTS;
}

bool isSupportedType(const QString& type)
{
    return isUdpType(type) || type == VideoSettings::videoSourceRTSP || type == VideoSettings::videoSourceTCP;
}

/// VideoManager adds the scheme itself for everything except RTSP, so store those as plain host:port.
QString normalizedUrl(const QString& type, const QString& url)
{
    QString result = url.trimmed();
    if (type == VideoSettings::videoSourceRTSP) {
        return result;
    }
    const qsizetype schemeEnd = result.indexOf(QStringLiteral("://"));
    if (schemeEnd >= 0) {
        result.remove(0, schemeEnd + 3);
    }
    if (isUdpType(type) && !result.isEmpty() && !result.contains(':')) {
        result.prepend(QStringLiteral("0.0.0.0:"));
    }
    return result;
}

}  // namespace

VideoSourceManager::VideoSourceManager(QObject* parent) : QObject(parent)
{
    _loadVideoSources();
}

bool VideoSourceManager::addSource(const QString& name, const QString& type, const QString& url)
{
    const QString cleanUrl = normalizedUrl(type, url);
    if (!isSupportedType(type) || cleanUrl.isEmpty()) {
        return false;
    }

    const QString cleanName = name.trimmed();
    _videoSources.append(QVariantMap{
        {kNameKey, cleanName.isEmpty() ? cleanUrl : cleanName},
        {kTypeKey, type},
        {kUrlKey, cleanUrl},
    });
    _saveVideoSources();
    emit videoSourcesChanged();
    return true;
}

void VideoSourceManager::removeSource(int index)
{
    if (index < 0 || index >= _videoSources.size()) {
        return;
    }
    _videoSources.removeAt(index);
    _saveVideoSources();
    emit videoSourcesChanged();
}

void VideoSourceManager::setSource(int index)
{
    if (index < 0 || index >= _videoSources.size()) {
        return;
    }

    const QVariantMap source = _videoSources.at(index).toMap();
    const QString type = source.value(kTypeKey).toString();
    const QString url = source.value(kUrlKey).toString();
    VideoSettings* const settings = SettingsManager::instance()->videoSettings();

    // Set the url before the type, so the new type never starts with the previous url.
    if (type == VideoSettings::videoSourceRTSP) {
        settings->rtspUrl()->setRawValue(url);
    } else if (type == VideoSettings::videoSourceTCP) {
        settings->tcpUrl()->setRawValue(url);
    } else {
        settings->udpUrl()->setRawValue(url);
    }
    settings->videoSource()->setRawValue(type);
}

void VideoSourceManager::_loadVideoSources()
{
    QSettings settings;
    const int size = settings.beginReadArray(kListKey);
    for (int i = 0; i < size; ++i) {
        settings.setArrayIndex(i);
        const QString type = settings.value(kTypeKey).toString();
        const QString url = settings.value(kUrlKey).toString();
        if (!isSupportedType(type) || url.isEmpty()) {
            continue;
        }
        _videoSources.append(QVariantMap{
            {kNameKey, settings.value(kNameKey).toString()},
            {kTypeKey, type},
            {kUrlKey, url},
        });
    }
    settings.endArray();
}

void VideoSourceManager::_saveVideoSources() const
{
    QSettings settings;
    settings.remove(kListKey);
    settings.beginWriteArray(kListKey, static_cast<int>(_videoSources.size()));
    for (int i = 0; i < _videoSources.size(); ++i) {
        const QVariantMap source = _videoSources.at(i).toMap();
        settings.setArrayIndex(i);
        settings.setValue(kNameKey, source.value(kNameKey));
        settings.setValue(kTypeKey, source.value(kTypeKey));
        settings.setValue(kUrlKey, source.value(kUrlKey));
    }
    settings.endArray();
}
