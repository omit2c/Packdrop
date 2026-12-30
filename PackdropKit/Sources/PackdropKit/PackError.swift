import Foundation

/// Everything that can go wrong, in words for people. The texts are looked up in the main bundle,
/// so the app shows them in its language and the command line tool in English.
public enum PackError: Error, Equatable, Sendable {
    case projectMissing(String), projectUnreadable(String), projectTooNew
    case outOfRange(String, Int, Int, Int), badColor(String), badName
    case noApp, appMissing(String), notAnApp(String), appHidden(String), pictureUnreadable(String), iconUnreadable(String)
    case outputExists(String), outputIsFolder(String), outputInsideApp, outputNotWritable(String), diskFull(needed: Int64?)
    case identityMissing(String), identityAmbiguous(String), signingFailed
    case notaryNeedsSignature, notaryAppNotSigned, notaryProfileMissing(String), notaryRejected(String), notaryFailed
    case appChanged, layoutChanged, imageDamaged, signatureBroken
    case tool(String)

    public var message: LocalizedStringResource {
        switch self {
        case .projectMissing(let path): "There is no project file at \(path)."
        case .projectUnreadable: "The project file is damaged or was edited by hand and contains a mistake."
        case .projectTooNew: "This project was saved by a newer version of Packdrop. Update Packdrop to open it."
        case .outOfRange(let field, let value, let low, let high): "“\(field)” is \(value), but it must be between \(low) and \(high)."
        case .badColor(let hex): "“\(hex)” is not a color. Write it like #E3EEF0."
        case .badName: "The volume name or the file name is empty or too long, or contains forbidden characters."
        case .noApp: "No app has been chosen yet."
        case .appMissing(let path): "The app is no longer at \(path)."
        case .notAnApp(let name): "“\(name)” is not a Mac app."
        case .appHidden(let name): "The name of “\(name)” starts with a dot, so Finder would hide the app. Rename it first."
        case .pictureUnreadable(let name): "The background picture “\(name)” is missing or can’t be read."
        case .iconUnreadable(let name): "The volume icon “\(name)” is missing or can’t be read."
        case .outputExists(let name): "“\(name)” already exists."
        case .outputIsFolder(let name): "“\(name)” is a folder. Choose another file name."
        case .outputInsideApp: "The image can’t be saved inside the app itself. Choose another folder."
        case .outputNotWritable(let path): "Packdrop can’t write to the folder \(path)."
        case .diskFull(let needed?): "There is not enough free space. Packing needs about \(needed.formatted(.byteCount(style: .file)))."
        case .diskFull(nil): "The disk is full."
        case .identityMissing(let name): "The certificate “\(name)” is not in your keychain, or it has expired."
        case .identityAmbiguous(let name): "There are several certificates called “\(name)” in your keychain. Choose one of them."
        case .signingFailed: "The image could not be signed. Signing needs access to your keychain and an internet connection."
        case .notaryNeedsSignature: "Apple only notarizes signed images. Choose a “Developer ID Application” certificate."
        case .notaryAppNotSigned: "Apple only notarizes apps signed with a “Developer ID Application” certificate. Sign the app first."
        case .notaryProfileMissing(let name): "The notarization profile “\(name)” does not work. Check its name and your internet connection."
        case .notaryRejected(let reasons): "Apple did not accept the image. \(reasons)"
        case .notaryFailed: "Notarization did not finish. Check your internet connection and try again."
        case .appChanged: "The app inside the image differs from the original. Was it changed while packing?"
        case .layoutChanged: "The window layout was not saved correctly in the image."
        case .imageDamaged: "The finished image is damaged."
        case .signatureBroken: "The signature of the finished image is not valid."
        case .tool(let name): "“\(name)” stopped with an error."
        }
    }

    /// Technical details for the log, if the message leaves them out.
    var detail: String? { if case .projectUnreadable(let text) = self { text } else { nil } }
}

extension PackError: LocalizedError {
    public var errorDescription: String? { String(localized: message) + (detail.map { "\n" + $0 } ?? "") }
}
