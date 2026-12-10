import Foundation
import OrbitalCore
import OrbitalAddons

/// Una pieza de `Services` que avisa por su llave (`rebuildTick`, `settingsTick`, `authTick`): la vista que la lee se vuelve a
/// pintar solo cuando esa llave cambia, no con cualquier aviso de los servicios.
@MainActor public protocol ServicesSlotKey { static var key: KeyPath<Services, Int> { get } }
public enum RebuildKey: ServicesSlotKey { public static var key: KeyPath<Services, Int> { \Services.rebuildTick } }
public enum SettingsKey: ServicesSlotKey { public static var key: KeyPath<Services, Int> { \Services.settingsTick } }
public enum AuthKey: ServicesSlotKey { public static var key: KeyPath<Services, Int> { \Services.authTick } }
public typealias Rebuilt<Value> = Slot<Value, RebuildKey>
public typealias SettingsSlot<Value> = Slot<Value, SettingsKey>
public typealias AuthSlot<Value> = Slot<Value, AuthKey>

@MainActor
@propertyWrapper
public struct Slot<Value, Key: ServicesSlotKey> {
    fileprivate var value: Value
    public init(wrappedValue: Value) { value = wrappedValue }

    @available(*, unavailable, message: "@Slot solo vale en Services")
    public var wrappedValue: Value {
        get { fatalError() }
        set { fatalError() }
    }

    public static subscript(
        _enclosingInstance services: Services,
        wrapped wrappedKeyPath: ReferenceWritableKeyPath<Services, Value>,
        storage storageKeyPath: ReferenceWritableKeyPath<Services, Slot<Value, Key>>
    ) -> Value {
        get {
            services.access(services, Key.key)
            return services[keyPath: storageKeyPath].value
        }
        set {
            services[keyPath: storageKeyPath].value = newValue
            services.slotChanged(Key.key)
        }
    }
}
