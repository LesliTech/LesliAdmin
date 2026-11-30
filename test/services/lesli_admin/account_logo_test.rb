require "test_helper"
require "base64"

module LesliAdmin
    class AccountLogoTest < ActiveSupport::TestCase
        fixtures :lesli_accounts
        set_fixture_class lesli_accounts: "Lesli::Account"

        setup do
            @account = lesli_accounts(:one)
            @service = AccountService.new(Struct.new(:account).new(@account))
        end

        test "saves and replaces the account logo without affecting another account" do
            assert @service.update(logo: image)
            first_blob = @account.reload.logo.blob_id

            assert @service.update(logo: image)
            assert_not_equal first_blob, @account.reload.logo.blob_id
            assert_not lesli_accounts(:two).logo.attached?
        end

        test "rejects unsupported formats and oversized images" do
            assert_not @service.update(logo: image(content_type: "text/plain"))
            assert @account.errors[:logo].present?

            oversized = ActiveStorage::Blob.new(
                filename: "large.png", content_type: "image/png", byte_size: 6.megabytes,
                key: SecureRandom.hex, checksum: "unused", service_name: "test", metadata: { identified: true }
            )
            assert_not @service.update(logo: oversized)
            assert @account.errors[:logo].present?
        end

        test "invalid updates preserve the stored logo including requested removal" do
            assert @service.update(logo: image)
            original_blob = @account.reload.logo.blob_id

            assert_not @service.update(name: "", remove_logo: "1")
            assert_equal original_blob, @account.reload.logo.blob_id

            assert_not @service.update(logo: image(content_type: "text/plain"))
            assert_equal original_blob, @account.reload.logo.blob_id
        end

        test "removes the logo and keeps it when removal is unchecked" do
            assert @service.update(logo: image)
            assert @service.update(remove_logo: "false")
            assert @account.reload.logo.attached?

            assert @service.update(remove_logo: "1")
            assert_not @account.reload.logo.attached?
        end

        test "renders the reusable upload field with the stored logo" do
            assert @service.update(logo: image)
            controller = Lesli::ApplicationLesliController.new
            controller.request = ActionDispatch::TestRequest.create
            view = controller.view_context
            html = view.form_with(model: @account, url: "/admin/account", builder: LesliView::Forms::Builder) do |form|
                view.render LesliView::Components::ImageUpload.new(
                    form: form, attribute: :logo, label: "Logo", help: "Up to 5 MB",
                    remove_label: "Remove", remove_attribute: :remove_logo
                )
            end
            assert_includes html, 'multipart/form-data'
            assert_includes html, 'name="account[logo]"'
            assert_includes html, 'name="account[remove_logo]"'
            assert_includes html, 'FileReader'
        end

        private

        def image(content_type: "image/png")
            # A real one-pixel PNG keeps the test independent from image processors.
            data = Base64.decode64("iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jRZkAAAAASUVORK5CYII=")
            { io: StringIO.new(data), filename: "logo.png", content_type: content_type, identify: false }
        end
    end
end
