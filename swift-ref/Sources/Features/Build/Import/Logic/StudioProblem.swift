import Foundation

/// What to say when the server refuses something in Build. Its own message is English and for
/// developers, so it only helps to choose one of our texts.
enum StudioProblem {
    static func textKey(for error: any Error) -> String {
        switch error {
        case let problem as ImportProblem: return problem.textKey
        case let failure as ProjectFailure: return failure.key
        case GameCDN.Failure.slow: return "studio.upload.error.slow"
        case is GameCDN.Failure, is GameShipment.Unusable: return "studio.upload.error.storage"
        case GameDelivery.Failure.lost: return "studio.upload.lost"
        default: break
        }
        guard let error = error as? APIError else { return "studio.error.server" }
        let says = error.says
        switch error.httpStatus {
        case 0: return error.rawCode == "network_error" ? "studio.error.connection" : "studio.error.server"
        case 400 where says("live version"): return "studio.error.confirmLive"
        case 403 where says("active account"), 401: return "studio.error.account"
        case 403, 404: return "studio.error.missing"
        case 409:
            if says("game limit") { return "studio.error.gameLimit" }
            if says("release limit") { return "studio.error.buildLimit" }
            if says("already registered") || says("reserved") { return "studio.error.exists" }
            if says("already in progress") { return "studio.error.busy" }
            if says("wait for a ready") { return "studio.error.wait" }
            return "studio.error.draftChanged"
        case 413: return "studio.upload.error.request"
        case 422:
            if says("MiB") { return "studio.upload.error.tooLarge" }
            if says("index.html first") { return "studio.upload.error.noEntry" }
            if says("does not match this project") { return "studio.upload.lost" }
            if says("relative file paths") { return "studio.upload.error.badPath" }
            if says("OnvoGame.mount") { return "studio.upload.error.notAGameScript" }
            if says("Invalid game JavaScript") { return "studio.upload.error.script" }
            if says("game image") { return "studio.error.image" }
            return "studio.error.invalid"
        case 429: return "studio.error.wait"
        case 503 where says("game file storage"): return "studio.upload.error.storage"
        case 503 where says("game files"): return "studio.error.files"
        case 500...: return "studio.error.server"
        default: return "studio.error.invalid"
        }
    }
}
