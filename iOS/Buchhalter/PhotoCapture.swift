import SwiftUI
import PhotosUI
import UIKit

// iOS-only: a cover from the photo library or the camera. The image goes
// through `CoverImage.normalize` like a dropped one on the Mac.

/// The editor's cover as a button: a tap opens Choose Photo… (the photo
/// library, no permission needed), Take Photo… (the camera, when the device
/// has one), then Find Cover without a cover and Remove Image with one.
struct PhoneCoverMenu<Cover: View>: View {
    var hasCover: Bool
    var canFind: Bool
    var onImage: (Data) -> Void
    var onFind: () -> Void
    var onRemove: () -> Void
    @ViewBuilder var cover: () -> Cover
    @State private var item: PhotosPickerItem?
    @State private var isPickingPhoto = false
    @State private var isTakingPhoto = false

    var body: some View {
        Menu {
            Button("Choose Photo…", systemImage: "photo") { isPickingPhoto = true }
            if UIImagePickerController.isSourceTypeAvailable(.camera) {
                Button("Take Photo…", systemImage: "camera") { isTakingPhoto = true }
            }
            if hasCover {
                Button("Remove Image", systemImage: "trash", role: .destructive, action: onRemove)
            } else {
                Button("Find Cover", systemImage: "magnifyingglass", action: onFind)
                    .disabled(!canFind)
            }
        } label: {
            cover()
        }
        .accessibilityLabel("Cover")
        .photosPicker(isPresented: $isPickingPhoto, selection: $item, matching: .images)
        .onChange(of: item) { _, picked in
            guard let picked else { return }
            Task {
                if let data = try? await picked.loadTransferable(type: Data.self) { onImage(data) }
                item = nil
            }
        }
        .fullScreenCover(isPresented: $isTakingPhoto) {
            CameraCapture { data in
                isTakingPhoto = false
                if let data { onImage(data) }
            }
            .ignoresSafeArea()
        }
    }
}

/// The system camera for one photo. Hands back the JPEG, or nil on Cancel.
struct CameraCapture: UIViewControllerRepresentable {
    var onFinish: (Data?) -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ picker: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(onFinish: onFinish) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let onFinish: (Data?) -> Void

        init(onFinish: @escaping (Data?) -> Void) {
            self.onFinish = onFinish
        }

        func imagePickerController(
            _ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            let image = info[.originalImage] as? UIImage
            onFinish(image?.jpegData(compressionQuality: 0.9))
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            onFinish(nil)
        }
    }
}
