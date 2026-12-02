import Foundation
import Flutter

/// Owns only the transfers. Dart still verifies and installs the archives.
final class EngineArchiveTransfers: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
  static let shared = EngineArchiveTransfers()
  static let sessionID = "com.vieneu.vieneuApp.engine-archives.v1"

  private var backgroundCompletion: (() -> Void)?
  private lazy var session: URLSession = {
    let config = URLSessionConfiguration.background(withIdentifier: Self.sessionID)
    config.sessionSendsLaunchEvents = true
    return URLSession(configuration: config, delegate: self, delegateQueue: .main)
  }()

  func reconnect(completion: @escaping () -> Void) {
    backgroundCompletion = completion
    _ = session
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard ["start", "progress", "pause"].contains(call.method) else {
      result(FlutterMethodNotImplemented)
      return
    }
    guard let args = call.arguments as? [[String: String]],
          !args.isEmpty, args.count <= 2,
          args.allSatisfy({ entry in
            guard let key = entry["key"], validKey(key),
                  let raw = entry["url"], let url = URL(string: raw) else { return false }
            return url.scheme == "https" && url.host != nil
          }) else {
      result(FlutterError(code: "invalid_archives", message: "Invalid engine archives", details: nil))
      return
    }

    session.getAllTasks { tasks in
      DispatchQueue.main.async {
        let active = tasks.filter { $0.state == .running || $0.state == .suspended }
        do {
          switch call.method {
          case "start":
            for entry in args {
              let key = entry["key"]!
              let file = try self.location(key)
              if FileManager.default.fileExists(atPath: file.path) { continue }
              if let task = active.first(where: { self.key(for: $0) == key }) {
                if task.state == .suspended { task.resume() }
                continue
              }
              try? FileManager.default.removeItem(at: file.appendingPathExtension("error"))
              let resume = file.appendingPathExtension("resume")
              let task: URLSessionDownloadTask
              if let data = try? Data(contentsOf: resume), !data.isEmpty {
                task = self.session.downloadTask(withResumeData: data)
                try? FileManager.default.removeItem(at: resume)
              } else {
                task = self.session.downloadTask(with: URL(string: entry["url"]!)!)
              }
              task.taskDescription = key
              do {
                try key.write(to: self.taskRecord(task), atomically: true, encoding: .utf8)
              } catch {
                task.cancel()
                throw error
              }
              task.resume()
            }
            result(nil)
          case "progress":
            result(try args.map { entry -> [String: Any] in
              let key = entry["key"]!
              let file = try self.location(key)
              if FileManager.default.fileExists(atPath: file.path) {
                return ["path": file.path]
              }
              if let task = active.first(where: { self.key(for: $0) == key }) {
                return ["running": true, "bytes": max(0, task.countOfBytesReceived)]
              }
              let error = try? String(contentsOf: file.appendingPathExtension("error"), encoding: .utf8)
              return error.map { ["error": $0] } ?? [:]
            })
          default:
            let keys = Set(args.compactMap { $0["key"] })
            let group = DispatchGroup()
            let toPause = try active.compactMap { task -> (URLSessionDownloadTask, URL)? in
              guard let task = task as? URLSessionDownloadTask,
                    let key = self.key(for: task), keys.contains(key) else { return nil }
              return (task, try self.location(key).appendingPathExtension("resume"))
            }
            for (task, resume) in toPause {
              group.enter()
              task.cancel { data in
                if let data = data { try? data.write(to: resume, options: .atomic) }
                group.leave()
              }
            }
            group.notify(queue: .main) { result(nil) }
          }
        } catch {
          result(FlutterError(code: "archive_transfer", message: error.localizedDescription, details: nil))
        }
      }
    }
  }

  func urlSession(
    _ session: URLSession,
    downloadTask: URLSessionDownloadTask,
    didFinishDownloadingTo temporary: URL
  ) {
    guard let key = self.key(for: downloadTask), let file = try? location(key) else { return }
    guard let response = downloadTask.response as? HTTPURLResponse,
          response.statusCode == 200 || response.statusCode == 206 else {
      recordError("Engine download failed (HTTP \((downloadTask.response as? HTTPURLResponse)?.statusCode ?? 0)).", at: file)
      return
    }
    do {
      if !FileManager.default.fileExists(atPath: file.path) {
        try FileManager.default.moveItem(at: temporary, to: file)
      }
      // The temporary URL is only valid during this callback. Keep the staged file
      // accessible after first unlock, including while the screen is locked.
      try FileManager.default.setAttributes(
        [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication],
        ofItemAtPath: file.path
      )
      try? FileManager.default.removeItem(at: file.appendingPathExtension("error"))
    } catch {
      recordError(error.localizedDescription, at: file)
    }
  }

  func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
    defer {
      if let record = try? taskRecord(task) { try? FileManager.default.removeItem(at: record) }
    }
    guard let error = error as NSError?, let key = self.key(for: task),
          let file = try? location(key),
          !(error.domain == NSURLErrorDomain && error.code == NSURLErrorCancelled) else { return }
    if let data = error.userInfo[NSURLSessionDownloadTaskResumeData] as? Data {
      try? data.write(to: file.appendingPathExtension("resume"), options: .atomic)
    }
    recordError(error.localizedDescription, at: file)
  }

  func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
    let completion = backgroundCompletion
    backgroundCompletion = nil
    completion?()
  }

  private func taskRecord(_ task: URLSessionTask) throws -> URL {
    try stagingDirectory().appendingPathComponent("task-\(task.taskIdentifier).key")
  }

  private func key(for task: URLSessionTask) -> String? {
    let value = task.taskDescription ?? (try? String(contentsOf: taskRecord(task), encoding: .utf8))
    guard let value = value, validKey(value) else { return nil }
    return value
  }

  private func validKey(_ key: String) -> Bool {
    key.range(of: #"^[a-zA-Z0-9_-]{1,64}/[a-f0-9]{64}$"#, options: .regularExpression) != nil
      && !key.contains(where: { $0.isWhitespace })
  }

  private func stagingDirectory() throws -> URL {
    let fm = FileManager.default
    var staging = try fm.url(
      for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true
    ).appendingPathComponent("vie-background-archives", isDirectory: true)
    if !fm.fileExists(atPath: staging.path) {
      try fm.createDirectory(at: staging, withIntermediateDirectories: true, attributes: [
        .protectionKey: FileProtectionType.completeUntilFirstUserAuthentication
      ])
      var values = URLResourceValues()
      values.isExcludedFromBackup = true
      try staging.setResourceValues(values)
    }
    return staging
  }

  private func location(_ key: String) throws -> URL {
    precondition(validKey(key))
    let file = try stagingDirectory().appendingPathComponent(key, isDirectory: false)
    try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true,
                           attributes: [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication])
    return file
  }

  private func recordError(_ message: String, at file: URL) {
    try? message.write(to: file.appendingPathExtension("error"), atomically: true, encoding: .utf8)
  }
}
