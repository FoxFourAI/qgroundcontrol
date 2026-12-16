#pragma once
#include <QtCore/QObject>
#include <QtCore/QSettings>

class Vehicle;

class ButtonInfo : public QObject
{
    Q_OBJECT
    Q_PROPERTY(int type READ type WRITE setType NOTIFY typeChanged FINAL)
    Q_PROPERTY(QStringList name READ name WRITE setName NOTIFY nameChanged FINAL)
    Q_PROPERTY(QStringList flightModes READ flightModes WRITE setFlightModes NOTIFY flightModesChanged FINAL)
    Q_PROPERTY(int defaultValue READ defaultValue WRITE setDefaultValue NOTIFY defaultValueChanged FINAL)
    Q_PROPERTY(int servoIndex READ servoIndex WRITE setServoIndex NOTIFY servoIndexChanged FINAL)
    Q_PROPERTY(int activeValue READ activeValue WRITE setActiveValue NOTIFY activeValueChanged FINAL)
    Q_PROPERTY(bool delayed READ delayed WRITE setDelayed NOTIFY delayedChanged FINAL)
public:
    enum KnownTypes
    {
        Unknown = -1,
        ServoButton,
        FlightModeButton,
        KnownTypesEnd
    };

    ButtonInfo(QObject* parent = nullptr) : QObject(parent) {};

    int type() const;
    void setType(int newType);

    QStringList name() const;
    void setName(const QStringList& newName);

    int defaultValue() const;
    void setDefaultValue(int newDefaultValue);

    int activeValue() const;
    void setActiveValue(int newActiveValue);

    int servoIndex() const;
    void setServoIndex(int newServoIndex);

    static QString typeKey;
    static QString nameKey;
    static QString flightModesKey;
    static QString servoIndexKey;
    static QString defaultValueKey;
    static QString activeValueKey;
    static QString delayedValueKey;

    QStringList flightModes() const;
    void setFlightModes(const QStringList& newFlightModes);

    bool delayed() const;
    void setDelayed(bool newDelayed);

signals:
    void nameChanged();
    void defaultValueChanged();
    void activeValueChanged();
    void servoIndexChanged();
    void typeChanged();
    void flightModesChanged();
    void holdToActiveChanged();

    void delayedChanged();

private:
    int _type = ServoButton;
    QStringList _name = {"Button", "Cancel"};
    int _defaultValue = 1000;  // default "closed" value for servo
    int _activeValue = 2000;   // default "open" value for servo
    int _servoIndex = 1;
    QStringList _flightModes = {"Guided", "Auto"};
    bool _holdToActive;
    bool _delayed = false;
};

class ButtonList : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QList<QObject*> buttons READ buttons NOTIFY listChanged)
public:
    ButtonList(Vehicle* vehicle, QObject* parent);
    ~ButtonList();
    QList<QObject*> buttons();
    Q_INVOKABLE void clear();
    Q_INVOKABLE void removeAt(int indx);
    Q_INVOKABLE void remove(QObject* entry);
    Q_INVOKABLE void append();
    Q_INVOKABLE QStringList knownButtonTypes();
signals:
    void listChanged();

private:
    void _loadList();
    void _saveList();
    Vehicle* _vehicle = nullptr;
    QList<QObject*> _buttons;
    static QString listKey;
};
