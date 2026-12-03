@preconcurrency import CoreMediaIO
import EndToEndLogic
import Foundation

/// The test camera as Core Media I/O's C interface shows it to the driver: its device, its output and input streams,
/// its custom property (docs/design/end-to-end-tests.md, "The test camera").
struct TestCameraDevice {
    /// The camera, which takes the vanish request.
    let id: CMIOObjectID
    /// The stream the camera sends from, whose format is the one its clients opened it in.
    let output: CMIOStreamID

    /// The test camera, once it is listed; stops on an older camera than the checkout's.
    static func find() throws -> TestCameraDevice? {
        guard let id = try device(TestCameraProtocol.camera) else { return nil }
        guard let output = try stream(of: id, direction: 1) else {
            throw DriverError("the test camera has no output stream; run scripts/end-to-end-setup")
        }
        return TestCameraDevice(id: id, output: output)
    }

    /// The feed device and the stream the driver writes the camera's frames into.
    static func feed() throws -> (id: CMIOObjectID, input: CMIOStreamID) {
        guard let id = try device(TestCameraProtocol.feed), let input = try stream(of: id, direction: 0) else {
            throw DriverError("\(TestCameraProtocol.feed.name) is not listed or has no input stream; run scripts/end-to-end-setup")
        }
        return (id, input)
    }

    private static func device(_ wanted: TestCameraProtocol.Device) throws -> CMIOObjectID? {
        guard let id = devices().first(where: { stringProperty(of: $0, kCMIODevicePropertyDeviceUID) == wanted.uniqueID }) else { return nil }
        try requireProtocol(of: id)
        return id
    }

    /// The device's stream of a direction, as Core Media I/O gives it: 0 an output a client writes into, 1 an input a
    /// client reads from.
    private static func stream(of id: CMIOObjectID, direction: UInt32) throws -> CMIOStreamID? {
        arrayProperty(of: id, kCMIODevicePropertyStreams).first { uint32Property(of: $0, kCMIOStreamPropertyDirection) == direction }
    }

    /// Every device's name as listed, with its protocol, for the image build's check.
    static func listed() throws -> [String] {
        let wanted = [TestCameraProtocol.camera, TestCameraProtocol.virtualCamera, TestCameraProtocol.feed]
        return try wanted.map { device in
            guard let id = devices().first(where: { stringProperty(of: $0, kCMIODevicePropertyDeviceUID) == device.uniqueID }) else {
                throw DriverError("\(device.name) is not listed; run scripts/end-to-end-setup")
            }
            try requireProtocol(of: id)
            return "\(device.name): \(stringProperty(of: id, kCMIODevicePropertyModelUID) ?? "?")"
        }
    }

    private static func requireProtocol(of id: CMIOObjectID) throws {
        let model = stringProperty(of: id, kCMIODevicePropertyModelUID) ?? ""
        guard TestCameraProtocol.version(ofModel: model) == TestCameraProtocol.version else {
            throw DriverError("the VM's test camera speaks \"\(model)\", the checkout \"\(TestCameraProtocol.model)\"; run scripts/end-to-end-setup")
        }
    }

    /// The size the output stream's clients opened it in.
    func activeSize() -> ScreenSize? {
        var address = Self.address(kCMIOStreamPropertyFormatDescription)
        var description: Unmanaged<CMFormatDescription>?
        var size = UInt32(MemoryLayout<Unmanaged<CMFormatDescription>?>.size)
        guard CMIOObjectGetPropertyData(output, &address, 0, nil, size, &size, &description) == noErr,
              let format = description?.takeRetainedValue() else { return nil }
        let dimensions = CMVideoFormatDescriptionGetDimensions(format)
        return ScreenSize(width: Int(dimensions.width), height: Int(dimensions.height))
    }

    /// Asks the camera to vanish and come back (`VanishRequest`).
    func vanish(_ request: VanishRequest) throws {
        var address = CMIOObjectPropertyAddress(
            mSelector: TestCameraProtocol.vanishSelector, mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
            mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain))
        let string = request.text as CFString
        var text = Unmanaged.passUnretained(string)
        let status = withExtendedLifetime(string) {
            CMIOObjectSetPropertyData(id, &address, 0, nil, UInt32(MemoryLayout<Unmanaged<CFString>>.size), &text)
        }
        guard status == noErr else { throw DriverError("the test camera did not take the vanish request: OSStatus \(status)") }
    }

    // MARK: Core Media I/O's properties

    static func devices() -> [CMIOObjectID] { arrayProperty(of: CMIOObjectID(kCMIOObjectSystemObject), kCMIOHardwarePropertyDevices) }

    static func address(_ selector: Int, scope: Int = kCMIOObjectPropertyScopeGlobal) -> CMIOObjectPropertyAddress {
        CMIOObjectPropertyAddress(mSelector: CMIOObjectPropertySelector(selector), mScope: CMIOObjectPropertyScope(scope),
                                  mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain))
    }

    static func arrayProperty(of object: CMIOObjectID, _ selector: Int, scope: Int = kCMIOObjectPropertyScopeGlobal) -> [CMIOObjectID] {
        var address = address(selector, scope: scope)
        var size: UInt32 = 0
        guard CMIOObjectGetPropertyDataSize(object, &address, 0, nil, &size) == noErr, size > 0 else { return [] }
        var ids = [CMIOObjectID](repeating: 0, count: Int(size) / MemoryLayout<CMIOObjectID>.size)
        var used: UInt32 = 0
        guard CMIOObjectGetPropertyData(object, &address, 0, nil, size, &used, &ids) == noErr else { return [] }
        return Array(ids.prefix(Int(used) / MemoryLayout<CMIOObjectID>.size))
    }

    static func stringProperty(of object: CMIOObjectID, _ selector: Int) -> String? {
        var address = address(selector)
        var value: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard CMIOObjectGetPropertyData(object, &address, 0, nil, size, &size, &value) == noErr else { return nil }
        return value?.takeRetainedValue() as String?
    }

    static func uint32Property(of object: CMIOObjectID, _ selector: Int) -> UInt32? {
        var address = address(selector)
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        guard CMIOObjectGetPropertyData(object, &address, 0, nil, size, &size, &value) == noErr else { return nil }
        return value
    }
}
