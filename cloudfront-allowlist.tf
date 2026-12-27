# Runs on every request to the website, before S3 is asked.
# 1. Only lets through pages and the file types that the site publishes.
# 2. Turns addresses like /about into /about/index.html.
# To publish a new file type, such as a PDF, add it to ALLOWED_TYPES.
resource "aws_cloudfront_function" "directory_index" {
  name    = "directory-index-${var.bucket_name}"
  runtime = "cloudfront-js-1.0"
  comment = "Allow only published file types, append index.html to pages"
  code    = <<-EOT
    // File types that the website publishes
    var ALLOWED_TYPES = /\.(?:html|css|js|png|jpg|jpeg|gif|webp|svg|ico|woff|woff2|ttf|eot|webmanifest)$/;

    // Single files that are fine although their type is not on the list
    var ALLOWED_FILES = /^\/(?:robots\.txt|sitemap\.xml|feed\.xml|\.well-known\/security\.txt)$/;

    // Folders that are never part of the website, whatever is in them
    var PRIVATE_FOLDERS = /^\/(?:logs|scripts|security-findings|docs|_[^\/]*|node_modules|vendor)(?:\/|$)/;

    function isAllowed(uri) {
      var path;
      try {
        path = decodeURIComponent(uri);
      } catch (e) {
        return false;
      }
      try {
        // Again, so that /%252egit is caught as well as /%2egit
        path = decodeURIComponent(path);
      } catch (e) {
        // A real percent sign in the address, nothing more to decode
      }
      path = path.toLowerCase().replace(/\\/g, '/').replace(/\/+/g, '/');

      if (ALLOWED_FILES.test(path)) {
        return true;
      }
      // Anything starting with a dot, such as /.env or /x/.git/config
      if (/\/\./.test(path) || PRIVATE_FOLDERS.test(path)) {
        return false;
      }
      // No file type means a page, such as /about
      var name = path.split('/').pop();
      return name.indexOf('.') === -1 || ALLOWED_TYPES.test(name);
    }

    function handler(event) {
      var request = event.request;
      var uri = request.uri;

      if (!isAllowed(uri)) {
        return {
          statusCode: 403,
          statusDescription: 'Forbidden',
          headers: { 'cache-control': { value: 'no-store' } }
        };
      }

      // Check if URI is missing file extension and doesn't end with /
      if (!uri.includes('.') && !uri.endsWith('/')) {
        request.uri += '/index.html';
      }
      // If URI ends with /, append index.html
      else if (uri.endsWith('/')) {
        request.uri += 'index.html';
      }

      return request;
    }
  EOT
}
