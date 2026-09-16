// --------------------------------------------------
// external
// --------------------------------------------------
use serde::Deserialize;

// --------------------------------------------------
// local
// --------------------------------------------------
use crate::prelude::*;

#[derive(Debug, Clone, Template)]
#[template(path = "projects/project-template.html")]
/// A template for displaying a single project
pub struct ProjectTemplate {
    /// The title of the page
    pub title: String,

    /// The name of the project
    pub name: String,

    /// The URL of the project
    pub url: String,

    /// The content of the project
    pub content: String,

    /// The "header/title" of the project
    pub header: ProjectHeader,

    /// The sidebar of the project page
    pub sidebar: SidebarType,

    /// The source type
    pub srctype: SourceType,
}

#[derive(Debug, Clone, Deserialize)]
/// A JSON file describing a project, used at the top of
/// every project page
pub struct ProjectHeader {
    /// The title of the project
    pub title: String,

    #[serde(rename = "collab-type")]
    /// The type of collaboration
    ///
    /// E.g. "Group", "Individual", etc
    pub collab_type: String,

    /// The status of the project
    ///
    /// E.g. "Completed", "Hiatus", etc.
    pub status: String,

    #[serde(deserialize_with = "empty_as_none")]
    /// The description of the project
    pub desc: Option<String>,

    #[serde(deserialize_with = "empty_as_none")]
    /// The date of the project. General, year/month
    pub date: Option<String>,

    #[serde(deserialize_with = "empty_as_none")]
    /// The location of the project
    pub location: Option<String>,

    #[serde(default)]
    /// The list of repositories associated with the project, if any
    pub repos: Vec<String>,

    #[serde(default)]
    /// Whether the project is hidden. Default is false
    ///
    /// When true, the project is fully excluded from deployment: no
    /// link on the projects index, no rendered page, and none of its
    /// files (assets included) are deployed. It remains only in source
    pub hidden: bool,

    #[serde(default, deserialize_with = "empty_as_none")]
    /// An external URL the project links to, in place of a page
    ///
    /// When set, the project has no `.html` or `.md` file: its link on
    /// the projects index and sidebar points here, and no page is rendered
    pub link: Option<String>,
}

/// Deserializes an empty string into [`None`]
fn empty_as_none<'de, D>(deserializer: D) -> Result<Option<String>, D::Error>
where
    D: serde::Deserializer<'de>,
{
    let opt = Option::<String>::deserialize(deserializer)?;
    Ok(opt.filter(|s| !s.is_empty()))
}
