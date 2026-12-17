#pragma once

#include <QtCore/QObject>
#include <QtCore/QString>
#include <QtCore/QVariantList>

/// User-editable list of named video sources. Each entry is a map with "name", "type" and "url",
/// where "type" is one of the VideoSettings::videoSource* values.
class VideoSourceManager : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariantList videoSources READ videoSources NOTIFY videoSourcesChanged FINAL)

public:
    explicit VideoSourceManager(QObject* parent = nullptr);

    QVariantList videoSources() const { return _videoSources; }

    /// Returns false if the type is unsupported or the url is empty.
    Q_INVOKABLE bool addSource(const QString& name, const QString& type, const QString& url);
    Q_INVOKABLE void removeSource(int index);
    /// Makes the entry the current video stream by writing it to VideoSettings.
    Q_INVOKABLE void setSource(int index);

signals:
    void videoSourcesChanged();

private:
    void _loadVideoSources();
    void _saveVideoSources() const;

    QVariantList _videoSources;
};
