require "test_helper"
require "base64"

module LesliAdmin
    class AccountsControllerTest < ActionController::TestCase
        class PageController < AccountsController
            skip_before_action :authenticate_request, :authorize_request, raise: false
            skip_around_action :set_privileges, raise: false
            skip_before_action :set_customizer, :set_locale, :load_notifications, :load_account_logo
            skip_before_action :load_announcements
            skip_after_action :log_requests, raise: false
            attr_accessor :current_user

            def self.controller_path
                "lesli_admin/accounts"
            end

            def log(payload)
                # Audit logging is independent from saving account branding.
            end
        end

        tests PageController
        fixtures :lesli_accounts
        set_fixture_class lesli_accounts: "Lesli::Account"

        setup do
            @routes = LesliAdmin::Engine.routes
            @account = lesli_accounts(:one)
            LesliAdmin::Account.create!(account: @account)
            @controller.current_user = Struct.new(:account, :effective_timezone).new(@account, "UTC")
        end

        test "uploads through the account CRUD and reloads the header for Turbo" do
            file = Tempfile.new(["account-logo", ".png"])
            file.binmode
            file.write(Base64.decode64("iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jRZkAAAAASUVORK5CYII="))
            file.close
            upload = Rack::Test::UploadedFile.new(file.path, "image/png")

            patch :update, params: { account: { logo: upload, id: lesli_accounts(:two).id } }, format: :turbo_stream

            assert_response :success
            assert @account.reload.logo.attached?
            assert_not lesli_accounts(:two).logo.attached?
            assert_includes response.body, 'Turbo.visit("/admin/account")'
        ensure
            file&.unlink
        end

        test "removes an uploaded logo through JSON" do
            @account.logo.attach(io: StringIO.new("image"), filename: "logo.png", content_type: "image/png", identify: false)

            patch :update, params: { account: { remove_logo: "1" } }, format: :json

            assert_response :success
            assert_not @account.reload.logo.attached?
        end
    end
end
