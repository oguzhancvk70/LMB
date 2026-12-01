import Foundation

public enum SocketClientError: Error, CustomStringConvertible {
    case connect(Int32), io, daemon(String), decode
    public var description: String {
        switch self {
        case .connect(let e): return "Daemon'a bağlanılamadı (\(String(cString: strerror(e))))"
        case .io: return "Soket G/Ç hatası"
        case .daemon(let s): return s
        case .decode: return "Yanıt çözülemedi"
        }
    }
}

public struct SocketClient: Sendable {
    public var path: String
    public var timeout: Int

    public init(path: String = LMB.socketPath, timeout: Int = 30) { self.path = path; self.timeout = timeout }

    public func send(_ cmd: Command, _ args: JSONValue? = nil) throws -> JSONValue? {
        let req = IPCRequest(cmd: cmd, args: args)
        var line = try IPCCoding.encoder.encode(req)
        line.append(0x0a)
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { throw SocketClientError.connect(errno) }
        defer { close(fd) }
        var tv = timeval(tv_sec: timeout, tv_usec: 0)
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))
        setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))
        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        withUnsafeMutableBytes(of: &addr.sun_path) { buf in
            let b = Array(path.utf8.prefix(buf.count - 1))
            buf.copyBytes(from: b)
            buf[b.count] = 0
        }
        let r = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
        guard r == 0 else { throw SocketClientError.connect(errno) }
        let sent = line.withUnsafeBytes { write(fd, $0.baseAddress, $0.count) }
        guard sent == line.count else { throw SocketClientError.io }
        var data = Data()
        var buf = [UInt8](repeating: 0, count: 65536)
        while true {
            let n = read(fd, &buf, buf.count)
            if n <= 0 { break }
            data.append(contentsOf: buf[0..<n])
            if buf[n - 1] == 0x0a { break }
        }
        guard let resp = try? IPCCoding.decoder.decode(IPCResponse.self, from: data) else { throw SocketClientError.decode }
        guard resp.ok else { throw SocketClientError.daemon(resp.error ?? "bilinmeyen hata") }
        return resp.data
    }

    public func status() throws -> DaemonStatus {
        guard let d = try send(.status) else { throw SocketClientError.decode }
        return try d.to(DaemonStatus.self)
    }
}
