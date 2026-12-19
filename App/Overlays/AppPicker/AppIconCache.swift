/// The picker's name for the shared ``AppIconProvider``, which every list of
/// apps uses so they all look apps up, and show a missing one, the same way.
///
/// The picker keeps one provider per opening (``AppPickerView``), so each
/// icon is found once per opening. The name stays only because the picker's
/// views still use it; they can name ``AppIconProvider`` directly and this
/// file can go.
typealias AppIconCache = AppIconProvider
