#!/usr/bin/env python3
import os, re, sys

src_root = sys.argv[1]
thunar_dir = os.path.join(src_root, "thunar")

def read_file(path):
    with open(path, "r", encoding="utf-8", errors="replace") as f:
        return f.read()

def write_file(path, data):
    with open(path, "w", encoding="utf-8") as f:
        f.write(data)

def patch_main_c(s):
    # Match full statement including nested _("Thunar") parentheses up to semicolon!
    s = re.sub(r'g_set_application_name\s*\([^;]*\)\s*;',
               'g_set_application_name ("Hikmah Files");', s)
    s = re.sub(r'(g_print\s*\(\s*"%s %s[^"]*"\s*,\s*)PACKAGE_NAME\b', r'\1"Hikmah Files"', s)
    return s

def patch_dialogs_c(s):
    s = re.sub(r'("program-name"\s*,\s*)PACKAGE_NAME\b', r'\1"Hikmah Files"', s)
    s = re.sub(r'("program-name"\s*,\s*)_\(\s*"[^"]*"\s*\)', r'\1"Hikmah Files"', s)
    s = re.sub(r'("logo-icon-name"\s*,\s*)"[^"]*"', r'\1"hikmah-files"', s)
    s = re.sub(r'("website"\s*,\s*)"[^"]*"', r'\1"https://github.com/cobragolem-tech/hikmahstore"', s)
    s = re.sub(
        r'("comments"\s*,\s*)_?\(\s*(?:"[^"]*"\s*)+\)',
        r'\1"Hikmah Files - Official File Manager for Hikmah OS 2.0 (Zahida)\\nBased on Thunar (GPLv2+)"',
        s,
        flags=re.S
    )
    return s

def patch_window_c(s):
    s = re.sub(r'_\(\s*"Thunar"\s*\)', '"Hikmah Files"', s)
    s = re.sub(r'_\(\s*" - Thunar"\s*\)', '" - Hikmah Files"', s)
    s = re.sub(r'_\(\s*"%s - Thunar"\s*\)', '"%s - Hikmah Files"', s)
    s = s.replace('" - Thunar"', '" - Hikmah Files"')
    s = s.replace('"%s - Thunar"', '"%s - Hikmah Files"')
    s = s.replace('"Thunar File Manager"', '"Hikmah Files"')
    s = re.sub(r'(\bgtk_window_set_title\s*\([^;]*?)"Thunar"', r'\1"Hikmah Files"', s)
    s = re.sub(r'(-\s*%s"\s*,\s*[^,]+,\s*)PACKAGE_NAME\b', r'\1"Hikmah Files"', s)
    s = re.sub(r'(g_string_append\s*\([^,]+,\s*)" - Thunar"', r'\1" - Hikmah Files"', s)
    s = re.sub(r'(g_strdup_printf\s*\([^;]*?)"Thunar"', r'\1"Hikmah Files"', s)

    if "hikmah_is_allowed_user_path" not in s:
        if "#include <unistd.h>" not in s:
            s = "#include <unistd.h>\n" + s

        jail_helper = '''
/* ==========================================================================
 * Hikmah OS 2.0 (Zahida) - Bulletproof User-Jail Guard
 * Regular users stay inside /home/<user> (+ mounted removable drives).
 * Root (euid == 0) automatically unlocks full '/' filesystem access.
 * ========================================================================== */
static gboolean
hikmah_is_allowed_user_path (const gchar *path)
{
  const gchar *home;
  gsize        hlen;

  if (geteuid () == 0 || path == NULL)
    return TRUE;

  home = g_get_home_dir ();
  if (home != NULL && home[0] != '\\0')
    {
      hlen = strlen (home);
      if (strcmp (path, home) == 0 ||
          (strncmp (path, home, hlen) == 0 && path[hlen] == '/'))
        return TRUE;
    }

  if (strncmp (path, "/media/", 7) == 0 ||
      strncmp (path, "/run/media/", 11) == 0 ||
      strncmp (path, "/mnt/", 5) == 0)
    return TRUE;

  return FALSE;
}

'''
        m = re.search(
            r'(void\s+thunar_window_set_current_directory\s*\(\s*ThunarWindow\s*\*\s*(\w+)\s*,\s*ThunarFile\s*\*\s*(\w+)\s*\)\s*\{)',
            s
        )
        if m:
            win_var, dir_var = m.group(2), m.group(3)
            fn_start, brace_pos = m.start(), m.end()
            body_slice = s[brace_pos : brace_pos + 1200]
            insert_rel = 0
            for rm in re.finditer(r'^[ \t]*_?thunar_return_if_fail\s*\([^;]*;\s*\n', body_slice, re.M):
                insert_rel = rm.end()

            jail_check = f'''
  /* Hikmah OS 2.0 User-Jail: clamp non-root navigation to user home + removable media */
  if ({dir_var} != NULL && geteuid () != 0)
    {{
      GFile *h_gfile = thunar_file_get_file ({dir_var});
      gchar *h_path  = (h_gfile != NULL) ? g_file_get_path (h_gfile) : NULL;
      if (h_path != NULL && !hikmah_is_allowed_user_path (h_path))
        {{
          GFile      *home_gf = g_file_new_for_path (g_get_home_dir ());
          ThunarFile *home_tf = thunar_file_get (home_gf, NULL);
          g_object_unref (home_gf);
          g_free (h_path);
          if (home_tf != NULL)
            {{
              if (home_tf != {dir_var})
                thunar_window_set_current_directory ({win_var}, home_tf);
              g_object_unref (home_tf);
            }}
          return;
        }}
      g_free (h_path);
    }}
'''
            ins_abs = brace_pos + insert_rel
            s = s[:fn_start] + jail_helper + s[fn_start:ins_abs] + jail_check + s[ins_abs:]
            print("  [OK] User-Jail injected in thunar/thunar-window.c")
    return s

def patch_shortcuts_c(s):
    if "hikmah_hide_root_shortcut" not in s:
        if "#include <unistd.h>" not in s:
            s = "#include <unistd.h>\n" + s
        pat = re.compile(r'([ \t]*)(\w+)\s*=\s*thunar_g_file_new_for_root\s*\(\s*\)\s*;')
        def repl(m):
            ind, var = m.group(1), m.group(2)
            return f"{ind}/* hikmah_hide_root_shortcut */\n{ind}{var} = (geteuid () == 0) ? thunar_g_file_new_for_root () : NULL;"
        s, n = pat.subn(repl, s, count=1)
        if n > 0:
            print("  [OK] Hidden raw '/' shortcut for non-root in thunar-shortcuts-model.c")
    return s

def patch_generic_ui_strings(s):
    def repl_trans(m):
        prefix, inner = m.group(1), m.group(2)
        inner = inner.replace("Thunar File Manager", "Hikmah Files")
        inner = inner.replace("Thunar", "Hikmah Files")
        return f'{prefix}("{inner}")'
    s = re.sub(r'(N?_)\("([^"]*Thunar[^"]*)"\)', repl_trans, s)
    s = s.replace('"org.xfce.thunar"', '"hikmah-files"')
    return s

patched_count = 0
for fname in sorted(os.listdir(thunar_dir)):
    if not fname.endswith(".c"):
        continue
    fpath = os.path.join(thunar_dir, fname)
    old = read_file(fpath)
    new = old
    if fname == "main.c":
        new = patch_main_c(new)
    elif fname == "thunar-dialogs.c":
        new = patch_dialogs_c(new)
    elif fname == "thunar-window.c":
        new = patch_window_c(new)
    elif fname == "thunar-shortcuts-model.c":
        new = patch_shortcuts_c(new)
    new = patch_generic_ui_strings(new)
    if new != old:
        write_file(fpath, new)
        patched_count += 1
        print(f"[PATCH] {fname}")

print(f"[SUMMARY] Patched {patched_count} Thunar source files cleanly!")
