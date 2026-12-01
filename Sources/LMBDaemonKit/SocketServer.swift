import Foundation
import LMBCore

public final class SocketServer: @unchecked Sendable {
    public typealias Handler = @Sendable (IPCRequest) async -> IPCResponse
    let path: String
    let allowedUID: @Sendable () -> uid_t?
    let handler: Handler
    private var fd: Int32 = -1

    public init(path: String = LMB.socketPath, allowedUID: @escaping @Sendable () -> uid_t?, handler: @escaping Handler) {
        self.path = path; self.allowedUID = allowedUID; self.handler = handler
    }

    public func start() throws {
        unlink(path)
        fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { throw SocketClientError.connect(errno) }
        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        withUnsafeMutableBytes(of: &addr.sun_path) { buf in
            let b = Array(path.utf8.prefix(buf.count - 1))
            buf.copyBytes(from: b); buf[b.count] = 0
        }
        let r = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
        guard r == 0 else { throw SocketClientError.connect(errno) }
        chmod(path, 0o666)
        guard listen(fd, 16) == 0 else { throw SocketClientError.connect(errno) }
        let listenFD = fd
        Thread.detachNewThread { [self] in
            while true {
                let c = accept(listenFD, nil, nil)
                if c < 0 { if errno == EINTR { continue }; break }
                Thread.detachNewThread { self.serve(c) }
            }
        }
        Log.info("socket dinleniyor: \(path)")
    }

    public func stop() { if fd >= 0 { close(fd); unlink(path) } }

    private func serve(_ c: Int32) {
        defer { close(c) }
        var uid: uid_t = 0, gid: gid_t = 0
        guard getpeereid(c, &uid, &gid) == 0 else { return }
        var tv = timeval(tv_sec: 30, tv_usec: 0)
        setsockopt(c, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))
        var data = Data()
        var buf = [UInt8](repeating: 0, count: 8192)
        while data.count < 1_000_000 {
            let n = read(c, &buf, buf.count)
            if n <= 0 { break }
            data.append(contentsOf: buf[0..<n])
            if buf[n - 1] == 0x0a { break }
        }
        let resp: IPCResponse
        if uid != 0 && uid != allowedUID() {
            Log.error("socket: reddedilen uid \(uid)")
            resp = IPCResponse(id: UUID(), ok: false, error: "yetkisiz kullanıcı (uid \(uid))")
        } else if let req = try? IPCCoding.decoder.decode(IPCRequest.self, from: data) {
            let sem = DispatchSemaphore(value: 0)
            let box = Locked<IPCResponse?>(nil)
            Task.detached { [handler] in box.value = await handler(req); sem.signal() }
            sem.wait()
            resp = box.value ?? IPCResponse(id: req.id, ok: false, error: "iç hata")
        } else {
            resp = IPCResponse(id: UUID(), ok: false, error: "geçersiz istek")
        }
        guard var out = try? IPCCoding.encoder.encode(resp) else { return }
        out.append(0x0a)
        out.withUnsafeBytes { p in
            var off = 0
            while off < p.count {
                let w = write(c, p.baseAddress! + off, p.count - off)
                if w <= 0 { break }
                off += w
            }
        }
    }
}
