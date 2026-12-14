package com.josport.josport

import androidx.core.content.FileProvider

/** JoSport's own provider class, so it never clashes with the plugins' FileProviders. */
class UpdateFileProvider : FileProvider()
