import Foundation
import PuzzleMechanics
import JavaScriptKit

// The exact shared engine owns logic, projection, validation and replay.
@JS func pictureJigsawWireRequest(_ text: String) -> String {
    String(decoding: PictureJigsawWireV1.handle(Data(text.utf8)), as: UTF8.self)
}
