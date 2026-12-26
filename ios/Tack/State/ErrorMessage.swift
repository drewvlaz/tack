import Foundation

func isCancellation(_ error: Error) -> Bool {
    error is CancellationError || (error as? URLError)?.code == .cancelled
}

func userMessage(for error: Error) -> String {
    if let error = error as? URLError {
        return error.code == .timedOut
            ? "That took too long. Try again."
            : "Couldn’t reach Tack. Check your connection."
    }
    guard let error = error as? APIError else {
        return "Something went wrong."
    }
    if error.message.contains("unsafe or invalid url") {
        return "That URL isn’t supported."
    }
    switch error.code {
    case "UNAUTHORIZED": return "Your session ended. Sign in again."
    case "FORBIDDEN": return "You don’t have permission to do that."
    case "NOT_FOUND": return "That’s no longer available."
    case "INTERNAL_SERVER_ERROR": return "Something went wrong."
    default: break
    }
    return error.message.hasPrefix("[") ? "Something went wrong." : error.message
}
